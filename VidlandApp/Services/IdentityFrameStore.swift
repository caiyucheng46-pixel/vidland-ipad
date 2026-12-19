import Foundation
import UIKit
import AVFoundation
import Photos

/// 身份证明帧：从「持证件全裸展示」视频中截取两帧——
///   VDL-FACE-FRAME  : 证件贴近面部的时刻（正脸确认）
///   VDL-BODY-FRAME  : 放下证件、全身展示的时刻（裸照确认）
/// 两帧来自同一段现场视频、同一起算时间，构成不可分割的成对证据。
///
/// 安全性质（生产级）：
///   - 通过 SecureAssetLoader 的 vdlsecure:// 方案按字节区间在内存解密，
///     全程不写明文临时文件、不进照片库、不经网络（消除 E4）。
///   - 帧 PNG 直接 AES-256-GCM 加密存入 SecureMediaVault。
///   - 预览/导出走内存；沙盒导出需用户点击，相册导出需再次明确同意。
final class IdentityFrameStore {

    static let shared = IdentityFrameStore()
    static let faceName = "VDL-FACE-FRAME"
    static let bodyName = "VDL-BODY-FRAME"
    static let legacyName = "VDL-IDENTITY-FRAME"

    private let lock = NSLock()
    private var faceByAsset: [String: String] = [:]
    private var bodyByAsset: [String: String] = [:]
    private let defaults = UserDefaults.standard
    private static let faceMapKey = "vdl.identity.face.map"
    private static let bodyMapKey = "vdl.identity.body.map"

    struct ProofFrames {
        var faceID: String
        var bodyID: String
        var sourceID: String
    }

    init() {
        faceByAsset = defaults.dictionary(forKey: Self.faceMapKey) as? [String: String] ?? [:]
        bodyByAsset = defaults.dictionary(forKey: Self.bodyMapKey) as? [String: String] ?? [:]
    }

    private func persist() {
        defaults.set(faceByAsset, forKey: Self.faceMapKey)
        defaults.set(bodyByAsset, forKey: Self.bodyMapKey)
    }

    /// 从加密视频截取正脸帧与全身帧，均加密入库。
    @discardableResult
    func extractProofFrames(from videoAssetId: String) throws -> ProofFrames {
        // SecureAssetLoader 直接从沙箱按区间解密，不落地明文。
        let loader = SecureAssetLoader(assetId: videoAssetId)
        let avAsset = loader.makeAsset()
        let gen = AVAssetImageGenerator(asset: avAsset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1600, height: 1600)

        let dur = CMTimeGetSeconds(avAsset.duration)
        let faceTime = CMTime(value: Int64(max(0, dur * 0.12) * 600), timescale: 600)
        let bodyTime = CMTime(value: Int64(max(0, dur * 0.55) * 600), timescale: 600)

        var faceCG: CGImage!
        var bodyCG: CGImage!
        do {
            faceCG = try gen.copyCGImage(at: faceTime, actualTime: nil)
            bodyCG = try gen.copyCGImage(at: bodyTime, actualTime: nil)
        } catch {
            let fallback = try gen.copyCGImage(at: .zero, actualTime: nil)
            faceCG = fallback; bodyCG = fallback
        }
        guard let facePNG = UIImage(cgImage: faceCG).pngData(),
              let bodyPNG = UIImage(cgImage: bodyCG).pngData() else {
            throw NSError(domain: "IdentityFrame", code: 1)
        }
        let face = try SecureMediaVault.shared.store(
            data: facePNG, ext: "png", kind: .natIdentity,
            label: Self.faceName, duration: 0,
            note: "正脸帧 · 源自持证件全裸展示视频 · 源 \(videoAssetId)")
        let body = try SecureMediaVault.shared.store(
            data: bodyPNG, ext: "png", kind: .natIdentity,
            label: Self.bodyName, duration: 0,
            note: "裸照帧 · 源自持证件全裸展示视频 · 源 \(videoAssetId)")
        lock.lock()
        faceByAsset[videoAssetId] = face.id
        bodyByAsset[videoAssetId] = body.id
        persist()
        lock.unlock()
        return ProofFrames(faceID: face.id, bodyID: body.id, sourceID: videoAssetId)
    }

    /// 兼容旧调用：返回全身帧 id。
    @discardableResult
    func extract(from videoAssetId: String) throws -> String {
        try extractProofFrames(from: videoAssetId).bodyID
    }

    /// 用户在时间轴上手动选定的时刻截帧并加密入库。
    /// role = "face" 写正脸帧，其余写全身帧；返回新帧 asset id。
    @discardableResult
    func captureFrame(from videoAssetId: String, at seconds: Double, role: String) throws -> String {
        let loader = SecureAssetLoader(assetId: videoAssetId)
        let avAsset = loader.makeAsset()
        let gen = AVAssetImageGenerator(asset: avAsset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1600, height: 1600)
        let t = CMTime(value: Int64(max(0, seconds) * 600), timescale: 600)
        let cg: CGImage
        do {
            cg = try gen.copyCGImage(at: t, actualTime: nil)
        } catch {
            cg = try gen.copyCGImage(at: .zero, actualTime: nil)
        }
        guard let png = UIImage(cgImage: cg).pngData() else {
            throw NSError(domain: "IdentityFrame", code: 3)
        }
        let isFace = (role == "face")
        let name = isFace ? Self.faceName : Self.bodyName
        let note = (isFace ? "正脸帧" : "裸照帧") + " · 用户手动选定 · 源 \(videoAssetId) · \(String(format: "%.1f", seconds))s"
        let a = try SecureMediaVault.shared.store(
            data: png, ext: "png", kind: .natIdentity,
            label: name, duration: 0, note: note)
        lock.lock()
        if isFace { faceByAsset[videoAssetId] = a.id } else { bodyByAsset[videoAssetId] = a.id }
        persist()
        lock.unlock()
        return a.id
    }

    /// 取任意视频的首帧作为海报图（内存截帧，不落明文）。
    func posterData(for assetId: String) -> Data? {
        let loader = SecureAssetLoader(assetId: assetId)
        let gen = AVAssetImageGenerator(asset: loader.makeAsset())
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 640, height: 640)
        guard let cg = try? gen.copyCGImage(at: .zero, actualTime: nil) else { return nil }
        return UIImage(cgImage: cg).jpegData(compressionQuality: 0.8)
    }

    /// 现场拍摄的正脸照直接登记为正脸帧（不经视频截帧）。
    func registerFaceImage(data: Data, sourceId: String) -> String? {
        guard let a = try? SecureMediaVault.shared.store(
            data: data, ext: "jpg", kind: .natIdentity,
            label: Self.faceName, duration: 0,
            note: "正脸帧 · 现场独立拍摄 · 源 \(sourceId)") else { return nil }
        let key = sourceId.isEmpty ? "standalone" : sourceId
        lock.lock()
        faceByAsset[key] = a.id
        persist()
        lock.unlock()
        return a.id
    }

    /// 该视频已被用户选定的帧 id。
    func selectedFrames(for videoAssetId: String) -> (face: String?, body: String?) {
        lock.lock(); defer { lock.unlock() }
        return (faceByAsset[videoAssetId], bodyByAsset[videoAssetId])
    }

    func frameId(for videoAssetId: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return bodyByAsset[videoAssetId]
    }
    func faceID(for videoAssetId: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return faceByAsset[videoAssetId]
    }
    func bodyID(for videoAssetId: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return bodyByAsset[videoAssetId]
    }

    /// 影像被删除时清掉 UserDefaults 悬挂映射，并擦除对应明文导出副本。
    func forget(assetID: String) {
        lock.lock()
        let fkeys = faceByAsset.filter { $0.value == assetID }.map { $0.key }
        let bkeys = bodyByAsset.filter { $0.value == assetID }.map { $0.key }
        fkeys.forEach { faceByAsset.removeValue(forKey: $0) }
        bkeys.forEach { bodyByAsset.removeValue(forKey: $0) }
        persist()
        lock.unlock()
        eraseExports(containing: String(assetID.prefix(8)))
    }

    func forgetAll(assetIDs: [String]) {
        assetIDs.forEach { forget(assetID: $0) }
        lock.lock()
        faceByAsset.removeAll(); bodyByAsset.removeAll()
        persist()
        lock.unlock()
        eraseAllExports()
    }

    private func exportsDir() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VDL-Exports", isDirectory: true)
    }

    private func eraseExports(containing token: String) {
        let dir = exportsDir()
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for name in items where name.contains(token) {
            wipe(dir.appendingPathComponent(name))
        }
    }

    private func eraseAllExports() {
        let dir = exportsDir()
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for name in items { wipe(dir.appendingPathComponent(name)) }
    }

    private func wipe(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try? Data(repeating: 0, count: 4096).write(to: url, options: .atomic)
        try? FileManager.default.removeItem(at: url)
    }

    /// 读取帧明文（仅内存，供预览/导出用；调用方用完即弃）。
    func frameData(_ frameId: String) -> Data? {
        switch SecureMediaVault.shared.openImage(frameId) {
        case .success(let d): return d
        case .failure: return nil
        }
    }

    /// 第一步导出：写到 App 沙盒（Documents）。
    @discardableResult
    func exportToSandbox(_ frameId: String, name: String) throws -> URL {
        guard let data = frameData(frameId) else {
            throw NSError(domain: "IdentityFrame", code: 2)
        }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VDL-Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name)-\(frameId.prefix(8)).png")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// 第二步导出：用户明确同意后写入系统相册。
    func exportToPhotos(_ frameId: String, completion: @escaping (Bool) -> Void) {
        guard let data = frameData(frameId), let img = UIImage(data: data) else {
            completion(false); return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                completion(false); return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: img)
            } completionHandler: { ok, _ in completion(ok) }
        }
    }
}

/// 身份帧预览：展示帧，提供「存到沙盒」「导出到相册」两条路径。
final class IdentityFramePreview: UIViewController {

    private let frameID: String
    private let frameName: String
    private let imageView = UIImageView()
    private let statusLabel = UILabel()

    init(frameID: String, name: String = IdentityFrameStore.bodyName) {
        self.frameID = frameID; self.frameName = name
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: 0x081626)
        title = frameName

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -120)
        ])
        if let data = IdentityFrameStore.shared.frameData(frameID) {
            imageView.image = UIImage(data: data)
        }
        statusLabel.textColor = UIColor(hex: 0xE8DCC0)
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -76)
        ])
        let bar = UIView()
        bar.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 70)
        ])
        let sandbox = UIButton(type: .system)
        sandbox.setTitle("导出到沙盒", for: .normal)
        sandbox.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        sandbox.tintColor = UIColor(hex: 0xC9A763)
        sandbox.frame = CGRect(x: 16, y: 12, width: 150, height: 46)
        sandbox.addTarget(self, action: #selector(toSandbox), for: .touchUpInside)
        sandbox.accessibilityLabel = "导出身份帧到软件沙盒"
        bar.addSubview(sandbox)
        let photo = UIButton(type: .system)
        photo.setTitle("导出到相册", for: .normal)
        photo.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        photo.tintColor = .systemRed
        photo.frame = CGRect(x: UIScreen.main.bounds.width - 166, y: 12, width: 150, height: 46)
        photo.addTarget(self, action: #selector(toPhotos), for: .touchUpInside)
        photo.accessibilityLabel = "导出身份帧到系统相册"
        bar.addSubview(photo)
    }

    @objc private func toSandbox() {
        if let url = try? IdentityFrameStore.shared.exportToSandbox(frameID, name: frameName) {
            statusLabel.text = "已导出到沙盒：\(url.lastPathComponent)"
        } else { statusLabel.text = "沙盒导出失败" }
    }
    @objc private func toPhotos() {
        IdentityFrameStore.shared.exportToPhotos(frameID) { [weak self] ok in
            DispatchQueue.main.async { self?.statusLabel.text = ok ? "已导出到相册" : "未写入相册" }
        }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
