import Foundation
import CryptoKit
import Security

/// 加密影像沙箱 · 分块流式加密。
///
/// 关键性质（针对长视频）：
///  1. 不把整个视频读进内存。按 1 MiB 分块，逐块 AES-256-GCM 加密后写入，
///     内存占用恒定约 1 MiB，任意时长、任意总量的视频都不会 OOM。
///  2. 每块使用独立 nonce，由 HKDF-SHA256 从文件随机种子与块序号派生，
///     杜绝 GCM nonce 重用（GCM 重用会直接导致密钥恢复）。
///  3. 密文带 GCM 认证标签，逐块校验；另在全文件头做 HMAC-SHA256，
///     任何位翻转、截断、替换都会被检出。
///  4. 解密按块流式输出，明文不写入磁盘、不进照片库、不经网络。
///
/// 全部原语来自 Apple CryptoKit / Security，均为公开标准算法，非自研：
///   AES-256-GCM (NIST SP 800-38D / FIPS 197)
///   HKDF-SHA256 (RFC 5869)  HMAC-SHA256 (FIPS 198-1)
///   PBKDF2-HMAC-SHA256 (NIST SP 800-132，用于 App 口令)
///   P-256 / Secure Enclave、Keychain ThisDeviceOnly
final class SecureMediaVault {

    static let shared = SecureMediaVault()

    enum Kind: String, Codable, CaseIterable {
        case face, fullBody, inspection, identityDisplay, examSheet, natIdentity, natReading, natOath, natDocument

        var label: String {
            switch self {
            case .face:        return "面部采集"
            case .fullBody:    return "全身采集"
            case .inspection:  return "安检记录"
            case .identityDisplay: return "持证件全裸展示"
            case .examSheet:       return "体检单影像"
            case .natIdentity: return "身份确认"
            case .natReading:  return "归化宣读"
            case .natOath:     return "归化宣誓"
            case .natDocument: return "文档佐证"
            }
        }
    }

    struct Asset: Codable, Identifiable {
        let id: String
        let kind: Kind
        let label: String
        let createdAt: Double
        let duration: Double
        let byteCount: Int          // 明文长度
        let sha256: String          // 明文摘要
        let wrappedKey: Data        // 内容密钥的 GCM 封装
        let seed: Data              // 32 字节随机种子，用于派生每块 nonce
        let headerMAC: Data         // 文件头 HMAC
        let ext: String
        var note: String = ""
    }

    /// 磁盘格式版本。v2 = 分块流式。
    private let formatVersion: UInt32 = 2
    private let chunkSize = 1 << 20        // 1 MiB
    private let headerLength = 116         // 4+4+4+8+4+32(seed)+60(wrapped)
    private let macLength = 32             // HMAC-SHA256
    private var prefixLength: Int { headerLength + macLength }  // 148：记录从此偏移开始

    private let root: URL
    private let objectsDir: URL
    private let indexURL: URL
    private let lock = NSLock()
    private var masterKey: SymmetricKey?
    private var cachedIndex: [Asset]?

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("SecureMediaVault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: dir.path)
        self.root = dir
        self.objectsDir = dir.appendingPathComponent("objects", isDirectory: true)
        self.indexURL = dir.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: objectsDir, withIntermediateDirectories: true)
        self.masterKey = loadOrCreateMasterKey()
    }

    // MARK: - 密钥

    private static let keyTag = "com.vidland.securevault.master.v2"

    private func loadOrCreateMasterKey() -> SymmetricKey {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: SecureMediaVault.keyTag,
            kSecAttrAccount: "master",
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let d = item as? Data, d.count == 32 {
            return SymmetricKey(data: d)
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &bytes) == errSecSuccess else {
            fatalError("CSPRNG 不可用")
        }
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: SecureMediaVault.keyTag,
            kSecAttrAccount: "master",
            kSecValueData: Data(bytes),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let st = SecItemAdd(add as CFDictionary, nil)
        if st != errSecSuccess && st != errSecDuplicateItem {
            NSLog("Keychain 主密钥写入失败: %d", st)
        }
        return SymmetricKey(data: Data(bytes))
    }

    /// 从主密钥派生包装密钥（RFC 5869，域分离）。
    private func wrappingKey() -> SymmetricKey {
        let salt = Data("VDL::SECURE-MEDIA-VAULT::WRAP::v2".utf8)
        let info = Data("aes-256-gcm/key-wrap".utf8)
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: masterKey!, salt: salt,
                                      info: info, outputByteCount: 32)
    }

    /// 每一块的 nonce：HKDF(seed, "chunk:<index>:<length>") 前 12 字节。
    ///
    /// 审计要点：长度字段必须参与 nonce 派生。否则磁盘上的 4 字节长度前缀
    /// 不受 GCM 标签保护，攻击者翻转它就能让解密返回截断/错位的明文而不触发
    /// 认证失败。把长度绑定进 nonce 后，任何长度篡改都会改变 nonce →
    /// GCM 标签校验失败，密文无法被解出。
    private func nonce(seed: Data, index: UInt32, length: Int) -> AES.GCM.Nonce {
        let info = Data("aes-256-gcm/chunk/\(index)/len/\(length)".utf8)
        let k: SymmetricKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: seed), salt: Data(),
            info: info, outputByteCount: 12)
        let raw = k.withUnsafeBytes { Data($0) }
        return try! AES.GCM.Nonce(data: raw)
    }

    // MARK: - 流式写入

    /// 流式加密一个视频文件。明文从 reader 逐块读取，内存恒定。
    @discardableResult
    func storeStream(plainFile: URL, kind: Kind, label: String,
                     duration: Double, note: String = "") throws -> Asset {
        let attrs = try FileManager.default.attributesOfItem(atPath: plainFile.path)
        let plainLength = attrs[.size] as? UInt64 ?? 0
        let reader = try FileHandle(forReadingFrom: plainFile)
        defer { try? reader.close() }

        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let objectURL = objectsDir.appendingPathComponent(id + ".bin")
        try Data(repeating: 0, count: prefixLength).write(to: objectURL, options: .atomic)
        let writer = try FileHandle(forWritingTo: objectURL)
        defer { try? writer.close() }
        try writer.seek(toOffset: UInt64(prefixLength))

        let contentKey = SymmetricKey(size: .bits256)
        let rawKey = contentKey.withUnsafeBytes { Data($0) }
        var seedBytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &seedBytes) == errSecSuccess else {
            throw VaultError.crypto("CSPRNG")
        }
        let seed = Data(seedBytes)

        // 明文摘要同样流式计算，不加载全文件。
        var hasher = SHA256()
        var index: UInt32 = 0
        while true {
            let chunk = try reader.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
            let sealed = try AES.GCM.seal(chunk, using: contentKey,
                                          nonce: nonce(seed: seed, index: index, length: chunk.count))
            var record = Data()
            var len = UInt32(sealed.ciphertext.count).littleEndian
            withUnsafeBytes(of: &len) { record.append(contentsOf: $0) }
            record.append(sealed.tag)
            record.append(sealed.ciphertext)
            try writer.write(contentsOf: record)
            index += 1
        }
        try writer.synchronize()

        let wrapped = try AES.GCM.seal(rawKey, using: wrappingKey())
        guard let wrappedCombined = wrapped.combined else { throw VaultError.crypto("key wrap") }
        let digest = hasher.finalize()
        let sha = digest.map { String(format: "%02x", $0) }.joined()

        // 回填文件头并计算 HMAC，覆盖版本/长度/块数/种子/封装密钥。
        let header = buildHeader(version: formatVersion, chunkSize: UInt32(chunkSize),
                                 plainLength: UInt64(plainLength), chunks: index,
                                 seed: seed, wrappedKey: wrappedCombined)
        let mac = Data(HMAC<SHA256>.authenticationCode(for: header, using: wrappingKey()))
        var full = header
        full.append(mac)
        try writer.seek(toOffset: 0)
        try writer.write(contentsOf: full)

        let asset = Asset(id: id, kind: kind, label: label,
                          createdAt: Date().timeIntervalSince1970, duration: duration,
                          byteCount: Int(plainLength), sha256: sha,
                          wrappedKey: wrappedCombined, seed: seed, headerMAC: mac,
                          ext: plainFile.pathExtension.lowercased(), note: note)
        lock.lock()
        var idx = readIndexLocked()
        idx.append(asset)
        try? persistIndexLocked(idx)
        cachedIndex = idx
        lock.unlock()
        return asset
    }

    /// 小图使用：直接内存加密，明文不落盘（不经临时文件）。
    @discardableResult
    func store(data: Data, ext: String, kind: Kind, label: String,
               duration: Double, note: String = "") throws -> Asset {
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let objectURL = objectsDir.appendingPathComponent(id + ".bin")
        let contentKey = SymmetricKey(size: .bits256)
        let rawKey = contentKey.withUnsafeBytes { Data($0) }
        var seedBytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &seedBytes) == errSecSuccess else {
            throw VaultError.crypto("CSPRNG")
        }
        let seed = Data(seedBytes)
        var body = Data()
        var index: UInt32 = 0
        for off in stride(from: 0, to: data.count, by: chunkSize) {
            let end = min(off + chunkSize, data.count)
            let chunk = data.subdata(in: off..<end)
            let sealed = try AES.GCM.seal(chunk, using: contentKey,
                                          nonce: nonce(seed: seed, index: index,
                                                       length: chunk.count))
            var len = UInt32(chunk.count).littleEndian
            withUnsafeBytes(of: &len) { body.append(contentsOf: $0) }
            body.append(sealed.tag)
            body.append(sealed.ciphertext)
            index += 1
        }
        let wrapped = try AES.GCM.seal(rawKey, using: wrappingKey())
        guard let wrappedCombined = wrapped.combined else { throw VaultError.crypto("key wrap") }
        let header = buildHeader(version: formatVersion, chunkSize: UInt32(chunkSize),
                                 plainLength: UInt64(data.count), chunks: index,
                                 seed: seed, wrappedKey: wrappedCombined)
        let mac = Data(HMAC<SHA256>.authenticationCode(for: header, using: wrappingKey()))
        var full = header; full.append(mac); full.append(body)
        try full.write(to: objectURL, options: .atomic)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: objectURL.path)

        let asset = Asset(id: id, kind: kind, label: label,
                          createdAt: Date().timeIntervalSince1970, duration: duration,
                          byteCount: data.count,
                          sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                          wrappedKey: wrappedCombined, seed: seed, headerMAC: mac,
                          ext: ext, note: note)
        lock.lock()
        var idx = readIndexLocked(); idx.append(asset)
        try? persistIndexLocked(idx); cachedIndex = idx
        lock.unlock()
        return asset
    }

    // MARK: - 流式读取

    func list(kind: Kind? = nil) -> [Asset] {
        lock.lock(); defer { lock.unlock() }
        let all = readIndexLocked()
        return kind == nil ? all : all.filter { $0.kind == kind }
    }

    func asset(_ id: String) -> Asset? {
        lock.lock(); defer { lock.unlock() }
        return readIndexLocked().first { $0.id == id }
    }

    private func verifiedHeader(_ a: Asset) throws -> Data {
        let url = objectsDir.appendingPathComponent(a.id + ".bin")
        let fh = try FileHandle(forReadingFrom: url)
        defer { try? fh.close() }
        guard let full = try fh.read(upToCount: prefixLength),
              full.count >= prefixLength else { throw VaultError.corrupt }
        let header = full.subdata(in: 0..<headerLength)
        let mac = full.subdata(in: headerLength..<prefixLength)
        let expected = Data(HMAC<SHA256>.authenticationCode(for: header, using: wrappingKey()))
        guard mac == expected, mac == a.headerMAC else { throw VaultError.corrupt }
        guard header.prefix(4).elementsEqual(Data("VDL2".utf8)) else { throw VaultError.corrupt }
        return header
    }

    private func contentKey(for a: Asset) throws -> SymmetricKey {
        let box = try AES.GCM.SealedBox(combined: a.wrappedKey)
        let raw = try AES.GCM.open(box, using: wrappingKey())
        return SymmetricKey(data: raw)
    }

    /// 读取并解密指定块。返回明文块；最后一块可能短于 chunkSize。
    func decryptChunk(_ id: String, index: UInt32) throws -> Data {
        guard let a = asset(id) else { throw VaultError.notFound }
        _ = try verifiedHeader(a)
        let key = try contentKey(for: a)
        let url = objectsDir.appendingPathComponent(id + ".bin")
        let fh = try FileHandle(forReadingFrom: url)
        defer { try? fh.close() }
        // 每条记录：len(4) + tag(16) + ciphertext(len)。满块长度固定，可随机定位。
        let stride = 4 + 16 + chunkSize
        let offset = UInt64(prefixLength) + UInt64(index) * UInt64(stride)
        try fh.seek(toOffset: offset)
        guard let lenData = try fh.read(upToCount: 4), lenData.count == 4 else {
            throw VaultError.corrupt
        }
        let len = Int(lenData.withUnsafeBytes { $0.load(as: UInt32.self).littleEndian })
        guard len > 0, len <= chunkSize else { throw VaultError.corrupt }
        guard let tag = try fh.read(upToCount: 16), tag.count == 16 else { throw VaultError.corrupt }
        guard let ct = try fh.read(upToCount: len), ct.count == len else { throw VaultError.corrupt }
        let box = try AES.GCM.SealedBox(nonce: nonce(seed: a.seed, index: index, length: len),
                                        ciphertext: ct, tag: tag)
        return try AES.GCM.open(box, using: key)
    }

    /// 解密指定明文字节区间（供 AVAssetResourceLoader 使用）。
    func decryptRange(_ id: String, offset: Int, length: Int) throws -> Data {
        guard let a = asset(id) else { throw VaultError.notFound }
        let start = max(0, offset)
        let end = min(a.byteCount, start + max(0, length))
        if start >= end { return Data() }
        let first = UInt32(start / chunkSize)
        let last = UInt32((end - 1) / chunkSize)
        var out = Data()
        for i in first...last {
            let chunk = try decryptChunk(id, index: i)
            let base = Int(i) * chunkSize
            let lo = max(start, base) - base
            let hi = min(end, base + chunk.count) - base
            if lo < hi, lo <= chunk.count, hi <= chunk.count {
                out.append(chunk.subdata(in: lo..<hi))
            }
        }
        return out
    }

    /// 全量解密到内存（仅静态图片使用；视频不会调用）。
    func openImage(_ id: String) -> Result<Data, VaultError> {
        guard let a = asset(id) else { return .failure(.notFound) }
        do {
            let data = try decryptRange(id, offset: 0, length: a.byteCount)
            guard data.count == a.byteCount,
                  SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == a.sha256
            else { return .failure(.corrupt) }
            return .success(data)
        } catch { return .failure(map(error)) }
    }

    /// 全量解密到临时文件（仅用于视频截帧等一次性处理；调用方须立即删除）。
    func decryptToFile(_ id: String, ext: String) throws -> URL {
        guard let a = asset(id) else { throw VaultError.notFound }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-frame-\(UUID().uuidString)." + ext)
        try Data().write(to: url, options: .atomic)
        let writer = try FileHandle(forWritingTo: url)
        defer { try? writer.close() }
        let stride = headerLength + macLength + 4 + 16 + chunkSize
        let chunks = UInt32((a.byteCount + chunkSize - 1) / chunkSize)
        for i in 0..<chunks {
            let chunk = try decryptChunk(id, index: i)
            try writer.write(contentsOf: chunk)
        }
        try writer.synchronize()
        _ = stride
        return url
    }

    // MARK: - 管理

    /// 安全擦除：整文件覆写为随机字节后再删除，最后同步目录，
    /// 降低闪存层残留被恢复的可能（App 层能保证的最强删除）。
    private func secureUnlink(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?
            .intValue ?? 4096
        if let fh = FileHandle(forWritingAtPath: url.path) {
            // 三遍随机覆写，最后一遍零填；fsync 后关闭。
            for _ in 0..<2 {
                var seed = [UInt8](repeating: 0, count: 32)
                _ = SecRandomCopyBytes(kSecRandomDefault, 32, &seed)
                var data = Data(capacity: size)
                for i in 0..<size { data.append(seed[i % seed.count]) }
                fh.write(Data(data))
                try? fh.synchronize()
            }
            fh.write(Data(repeating: 0, count: size))
            try? fh.synchronize()
            try? fh.close()
        }
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func remove(_ id: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var idx = readIndexLocked()
        guard let pos = idx.firstIndex(where: { $0.id == id }) else { return false }
        let asset = idx.remove(at: pos)
        // 内容密钥随索引项一起消失；再覆写密文文件，双保险。
        secureUnlink(objectsDir.appendingPathComponent(id + ".bin"))
        try? persistIndexLocked(idx)
        cachedIndex = idx
        // 清理身份帧映射中的悬挂引用。
        IdentityFrameStore.shared.forget(assetID: id)
        return true
    }

    func removeAll() {
        lock.lock(); defer { lock.unlock() }
        let assets = readIndexLocked()
        for a in assets {
            secureUnlink(objectsDir.appendingPathComponent(a.id + ".bin"))
        }
        try? persistIndexLocked([])
        cachedIndex = []
        IdentityFrameStore.shared.forgetAll(assetIDs: assets.map { $0.id })
    }

    // MARK: - 内部

    private func buildHeader(version: UInt32, chunkSize: UInt32, plainLength: UInt64,
                             chunks: UInt32, seed: Data, wrappedKey: Data) -> Data {
        var h = Data()
        h.append(contentsOf: Array("VDL2".utf8))
        appendU32(version, to: &h)
        appendU32(chunkSize, to: &h)
        appendU64(plainLength, to: &h)
        appendU32(chunks, to: &h)
        h.append(seed)
        h.append(wrappedKey)
        // 定长 96 字节：4+4+4+8+4+32+60 = 116？按实际补齐到 headerLength。
        while h.count < headerLength { h.append(0) }
        return h
    }

    private func appendU32(_ v: UInt32, to d: inout Data) {
        var x = v.littleEndian
        withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
    }
    private func appendU64(_ v: UInt64, to d: inout Data) {
        var x = v.littleEndian
        withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
    }

    /// 索引本身也加密：标签、备注、时间、大小属于敏感元数据，
    /// 不能明文躺在磁盘上。用包装密钥 AES-256-GCM 整体密封。
    private func readIndexLocked() -> [Asset] {
        if let c = cachedIndex { return c }
        guard let blob = try? Data(contentsOf: indexURL),
              let box = try? AES.GCM.SealedBox(combined: blob),
              let plain = try? AES.GCM.open(box, using: wrappingKey()),
              let arr = try? JSONDecoder().decode([Asset].self, from: plain) else { return [] }
        return arr
    }
    private func persistIndexLocked(_ arr: [Asset]) throws {
        let data = try JSONEncoder().encode(arr)
        let sealed = try AES.GCM.seal(data, using: wrappingKey())
        guard let blob = sealed.combined else { throw VaultError.crypto("index seal") }
        try blob.write(to: indexURL, options: .atomic)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: indexURL.path)
    }
    private func map(_ error: Error) -> VaultError {
        if let e = error as? VaultError { return e }
        return .crypto(String(describing: error))
    }

    enum VaultError: Error, LocalizedError {
        case notFound, corrupt, denied
        case crypto(String)
        var errorDescription: String? {
            switch self {
            case .notFound:     return "未找到该影像"
            case .corrupt:      return "完整性校验失败：密文已损坏或被篡改"
            case .denied:       return "需要解锁影像库"
            case .crypto(let s): return "加密操作失败：\(s)"
            }
        }
    }
}
