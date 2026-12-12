import Foundation
import UIKit
import Security

/// 体检单接收桥（健康体检中心 → 维兰德加密沙箱）。
///
/// 方向：体检 App 把体检单影像打包成 .vdlhealth 文件，通过系统「打开方式」
/// 交给维兰德；维兰德解析后把每张影像**加密存入本机沙箱**（SecureMediaVault），
/// 立即删除临时明文包。不走系统相册、不走网络。
///
/// 包格式（两侧共用）：
///   magic "VDLHEALTH" (9B) | version UInt8(1) | manifestLen UInt32BE |
///   manifest JSON | imageCount UInt32BE | [len UInt32BE | jpeg]...
///
/// 特异性：manifest 含 exportID/nonce/source/subjectRef；只接受
///   source == "tijian" 且 subjectRef 与当前主体一致的包。
/// 安全性：nonce 一次性重放拦截；magic/版本/长度全校验防篡改；
///   影像解密到内存后即 AES-256-GCM 入库；临时文件用后即删；无网络出口。
final class ExamSheetBridge {

    static let shared = ExamSheetBridge()
    static let expectedSource = "tijian"
    static let documentUTI = "com.vidland.healthpacket"
    private static let magic = Data("VDLHEALTH".utf8)
    private static let version: UInt8 = 1

    private let lock = NSLock()
    private var consumedNonces: Set<String> = []
    private let ledgerURL: URL = {
        let base = OfflineStore.defaultContainer()
        return base.appendingPathComponent("vdl.exam.nonces.json", isDirectory: false)
    }()

    private func loadNoncesLocked() {
        guard let d = try? Data(contentsOf: ledgerURL),
              let arr = try? JSONDecoder().decode([String].self, from: d) else { return }
        consumedNonces = Set(arr)
    }
    private func saveNoncesLocked() {
        guard let d = try? JSONEncoder().encode(Array(consumedNonces)) else { return }
        try? d.write(to: ledgerURL, options: [.atomic, .completeFileProtection])
    }

    struct Manifest: Codable {
        var exportID: String
        var nonce: String
        var source: String
        var subjectRef: String
        var mediaCount: Int
        var createdAt: String
        var note: String?
    }

    struct IntakeResult {
        var exportID: String
        var storedIDs: [String]
        var subjectRef: String
        var source: String
    }

    enum IntakeError: LocalizedError {
        case badMagic, badVersion, truncated, replay, wrongSource, subjectMismatch, empty
        var errorDescription: String? {
            switch self {
            case .badMagic: return "文件不是维兰德体检单格式"
            case .badVersion: return "体检单版本不受支持"
            case .truncated: return "体检单内容不完整或被篡改"
            case .replay: return "该体检单已被导入过（一次性令牌）"
            case .wrongSource: return "体检单来源不匹配"
            case .subjectMismatch: return "体检单档案号与当前主体不一致"
            case .empty: return "体检单不含影像"
            }
        }
    }

    /// 接收并入库。currentSubjectRef 为 nil 或空时不校验档案号。
    @discardableResult
    func intake(fileURL: URL, currentSubjectRef: String?) throws -> IntakeResult {
        let data = try Data(contentsOf: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        var off = 0
        func take(_ n: Int) throws -> Data {
            guard n >= 0, off + n <= data.count else { throw IntakeError.truncated }
            let d = data.subdata(in: off..<(off + n)); off += n; return d
        }
        func u32(_ d: Data) -> UInt32 { d.withUnsafeBytes { UInt32(bigEndian: $0.load(as: UInt32.self)) } }

        guard try take(Self.magic.count) == Self.magic else { throw IntakeError.badMagic }
        guard try take(1).first == Self.version else { throw IntakeError.badVersion }
        let mlen = u32(try take(4))
        guard mlen > 0 && mlen < 1_000_000 else { throw IntakeError.truncated }
        let manifest = try JSONDecoder().decode(Manifest.self, from: try take(Int(mlen)))

        lock.lock()
        loadNoncesLocked()
        let replay = consumedNonces.contains(manifest.nonce)
        if !replay { consumedNonces.insert(manifest.nonce); saveNoncesLocked() }
        lock.unlock()
        guard !replay else { throw IntakeError.replay }
        guard manifest.source.lowercased() == Self.expectedSource else { throw IntakeError.wrongSource }
        // E2：优先用调用方给的当前主体；否则从本机登记册读取当前会话主体。
        let effectiveRef: String? = {
            if let c = currentSubjectRef, !c.isEmpty { return c }
            return OfflineStore.shared.get("vdl.v1.session")
        }()
        if let cur = effectiveRef, !cur.isEmpty, manifest.subjectRef != cur {
            throw IntakeError.subjectMismatch
        }

        let count = u32(try take(4))
        guard count > 0 && count <= 20 else { throw IntakeError.empty }

        var stored: [String] = []
        for _ in 0..<count {
            let ilen = u32(try take(4))
            guard ilen > 0 else { throw IntakeError.truncated }
            let jpg = try take(Int(ilen))
            let asset = try SecureMediaVault.shared.store(
                data: jpg, ext: "jpg", kind: .examSheet,
                label: "体检单 \(manifest.exportID)",
                duration: 0,
                note: "来源=\(manifest.source) · 令牌=\(String(manifest.nonce.prefix(8))) · 档案=\(manifest.subjectRef)")
            stored.append(asset.id)
        }
        return IntakeResult(exportID: manifest.exportID, storedIDs: stored,
                            subjectRef: manifest.subjectRef, source: manifest.source)
    }
}
