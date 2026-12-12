import Foundation
import Security
import CryptoKit

/// 本机密库引擎，替代服务端的 /api/vault/open 与 /api/vault/seed。
///
/// 信封格式与桌面端一致：AES-256-GCM 加密业务数据，RSA-OAEP/SHA-256 包裹
/// AES 密钥。私钥随应用内嵌（两代密钥环），按信封 kid 选代，保证旧存档里
/// 的历史信封同样可解。所有解密都在本机完成，不经过任何网络。
final class OfflineVault {

    static let shared = OfflineVault()

    private var keysByKid: [String: SecKey] = [:]
    private var activeKid: String = ""
    private let lock = NSLock()

    private init() { loadKeys() }

    var publicKid: String { activeKid }

    private func loadKeys() {
        guard let dir = Bundle.main.url(forResource: "Keys", withExtension: nil),
              let pems = try? FileManager.default.contentsOfDirectory(
                  at: dir, includingPropertiesForKeys: nil)
        else { return }
        for url in pems where url.pathExtension == "pem" {
            guard let pem = try? String(contentsOf: url, encoding: .utf8),
                  let key = secKey(fromPEM: pem) else { continue }
            let kid = url.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "priv-", with: "")
            keysByKid[kid] = key
        }
        // 活动代由 active-kid.txt 指定，与桌面端密钥环的 active 一致。
        if let markURL = Bundle.main.url(forResource: "active-kid", withExtension: "txt"),
           let mark = try? String(contentsOf: markURL, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
           keysByKid[mark] != nil {
            activeKid = mark
        } else {
            activeKid = keysByKid.keys.sorted().last ?? ""
        }
    }

    /// 解密 Chancellery 信封，返回明文业务对象。
    func open(envelope env: [String: Any]) -> Result<[String: Any], VaultError> {
        lock.lock(); defer { lock.unlock() }
        guard let ekB64 = env["ek"] as? String,
              let ivB64 = env["iv"] as? String,
              let ctB64 = env["ct"] as? String,
              let ek = Data(base64URL: ekB64),
              let iv = Data(base64URL: ivB64),
              let ct = Data(base64URL: ctB64) else {
            return .failure(.malformed)
        }
        let kid = env["kid"] as? String ?? activeKid
        guard let priv = keysByKid[kid] ?? keysByKid[activeKid] else {
            return .failure(.unknownKey)
        }
        var error: Unmanaged<CFError>?
        guard let wrapped = SecKeyCreateDecryptedData(
            priv, .rsaEncryptionOAEPSHA256, ek as CFData, &error) as Data? else {
            return .failure(.decrypt)
        }
        // Web Crypto 输出 ct = ciphertext || tag；CryptoKit 的 combined
        // 期望 nonce || ciphertext || tag，按此拼接即可直接 open。
        let combined = iv + ct
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let plain = try AES.GCM.open(
                box, using: SymmetricKey(data: wrapped))
            guard let obj = try? JSONSerialization.jsonObject(with: plain) as? [String: Any]
            else { return .failure(.malformed) }
            return .success(obj)
        } catch {
            return .failure(.decrypt)
        }
    }

    enum VaultError: Error {
        case malformed, unknownKey, decrypt
    }

    func broadcastSeed() -> String {
        guard let url = Bundle.main.url(forResource: "broadcast", withExtension: "seed"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - PEM → SecKey

    private func secKey(fromPEM pem: String) -> SecKey? {
        let lines = pem.components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") && !$0.hasPrefix(" ") && !$0.isEmpty }
        let b64 = lines.joined()
        guard let der = Data(base64Encoded: b64) else { return nil }
        let attrs: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
            kSecAttrIsPermanent: false
        ]
        var error: Unmanaged<CFError>?
        return SecKeyCreateWithData(der as CFData, attrs as CFDictionary, &error)
    }
}

// MARK: - Base64URL

extension Data {
    init?(base64URL s: String) {
        var t = s.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let pad = (4 - t.count % 4) % 4
        t += String(repeating: "=", count: pad)
        self.init(base64Encoded: t)
    }
}
