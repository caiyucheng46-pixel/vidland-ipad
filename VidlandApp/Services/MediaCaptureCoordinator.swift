import Foundation
import UIKit
import WebKit
import AVFoundation

/// 原生影像采集协调器。由 WKWebView 中的 JS 通过 window.vdlNative 调用，
/// 调用相机 / 录像，录制完成后立即送入加密沙箱，原始明文文件随即删除。
///
/// 不设时长上限、不设总量上限：录像质量取系统可用最高档，不配置
/// videoMaximumDuration。避免任何长期缓存：明文仅存在于系统临时目录，
/// 加密后立刻移除；不写入照片库。
final class MediaCaptureCoordinator: NSObject, WKScriptMessageHandler {

    static let shared = MediaCaptureCoordinator()

    private var pending: ((String?) -> Void)?
    private weak var presenter: UIViewController?
    private var currentKind: SecureMediaVault.Kind = .inspection
    private var currentLabel: String = ""
    private var currentNote: String = ""
    private var lastVideoStart: Date?
    private var currentToken: String = ""

    func attach(presenter: UIViewController) {
        self.presenter = presenter
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
        currentToken = body["_token"] as? String ?? ""
        switch action {
        case "capture":
            let kindRaw = body["kind"] as? String ?? "inspection"
            let kind = SecureMediaVault.Kind(rawValue: kindRaw) ?? .inspection
            let label = body["label"] as? String ?? kind.label
            let note = body["note"] as? String ?? ""
            let mode = body["mode"] as? String ?? "video"
            capture(kind: kind, label: label, note: note, mode: mode)
        case "inspectRecord":
            let kindRaw = body["kind"] as? String ?? "inspection"
            let kind = SecureMediaVault.Kind(rawValue: kindRaw) ?? .inspection
            let label = body["label"] as? String ?? kind.label
            let note = body["note"] as? String ?? ""
            let script = body["script"] as? [String] ?? []
            let prepare = body["prepare"] as? Int ?? 3
            inspectRecord(kind: kind, label: label, note: note,
                          script: script, prepare: prepare)
        case "list":
            let kindRaw = body["kind"] as? String
            let kind = kindRaw.flatMap(SecureMediaVault.Kind.init(rawValue:))
            let assets = SecureMediaVault.shared.list(kind: kind).map { a -> [String: Any] in
                ["id": a.id, "kind": a.kind.rawValue, "label": a.label,
                 "duration": a.duration, "byteCount": a.byteCount,
                 "createdAt": a.createdAt, "note": a.note]
            }
            callback(["action": "list", "assets": assets])
        case "listExamSheets":
            let assets = SecureMediaVault.shared.list(kind: .examSheet).map { a -> [String: Any] in
                ["id": a.id, "label": a.label, "byteCount": a.byteCount,
                 "createdAt": a.createdAt, "note": a.note]
            }
            callback(["action": "listExamSheets", "ok": true, "assets": assets])
        case "openFramePair":
            if let vid = body["videoId"] as? String, let presenter = presenter {
                let vc = FramePairViewer(videoId: vid)
                let nav = UINavigationController(rootViewController: vc)
                nav.modalPresentationStyle = .formSheet
                nav.navigationBar.tintColor = UIColor(red: 0.788, green: 0.663, blue: 0.388, alpha: 1)
                presenter.present(nav, animated: true)
                callback(["action": "openFramePair", "ok": true])
            }
        case "captureFaceFrame":
            // 正脸帧独立采集：现场拍一张正脸照，加密入库并登记为正脸帧。
            let source = body["sourceId"] as? String ?? ""
            self.currentToken = body["_token"] as? String ?? ""
            captureFaceFrame(sourceId: source)
        case "pickIdentityFrames":
            if let vid = body["videoId"] as? String, let presenter = presenter {
                let picker = IdentityFramePicker(videoId: vid)
                picker.onDone = { [weak self] faceID, bodyID in
                    guard let self = self else { return }
                    var p: [String: Any] = ["action": "pickIdentityFrames", "ok": true,
                                            "videoId": vid]
                    if let f = faceID { p["faceId"] = f }
                    if let b = bodyID { p["bodyId"] = b; p["id"] = b; p["name"] = IdentityFrameStore.bodyName }
                    self.callback(p)
                }
                let nav = UINavigationController(rootViewController: picker)
                nav.modalPresentationStyle = .fullScreen
                nav.navigationBar.tintColor = UIColor(red: 0.788, green: 0.663, blue: 0.388, alpha: 1)
                presenter.present(nav, animated: true)
            }
        case "extractIdentityFrame":
            if let vid = body["videoId"] as? String {
                do {
                    let fid = try IdentityFrameStore.shared.extract(from: vid)
                    callback(["action": "extractIdentityFrame", "ok": true,
                              "id": fid, "name": IdentityFrameStore.bodyName])
                } catch {
                    callback(["action": "extractIdentityFrame", "ok": false,
                              "error": error.localizedDescription])
                }
            }
        case "getAssetDataURL":
            if let aid = body["assetId"] as? String,
               let a = SecureMediaVault.shared.asset(aid) {
                if a.ext == "jpg" || a.ext == "png" {
                    switch SecureMediaVault.shared.openImage(aid) {
                    case .success(let d):
                        let mime = a.ext == "png" ? "image/png" : "image/jpeg"
                        callback(["action": "getAssetDataURL", "ok": true,
                                  "dataURL": "data:\(mime);base64," + d.base64EncodedString()])
                    case .failure(let e):
                        callback(["action": "getAssetDataURL", "ok": false,
                                  "error": e.localizedDescription])
                    }
                } else {
                    // 视频：取首帧作为海报图，供管理端列表中预览。
                    if let poster = IdentityFrameStore.shared.posterData(for: aid) {
                        callback(["action": "getAssetDataURL", "ok": true,
                                  "dataURL": "data:image/jpeg;base64," + poster.base64EncodedString()])
                    } else {
                        callback(["action": "getAssetDataURL", "ok": false])
                    }
                }
            } else {
                callback(["action": "getAssetDataURL", "ok": false])
            }
        case "playAsset":
            if let aid = body["assetId"] as? String, let presenter = presenter,
               SecureMediaVault.shared.asset(aid) != nil {
                let vc = SecureVideoPlayer(assetId: aid)
                let nav = UINavigationController(rootViewController: vc)
                nav.modalPresentationStyle = .fullScreen
                presenter.present(nav, animated: true)
                callback(["action": "playAsset", "ok": true])
            } else {
                callback(["action": "playAsset", "ok": false])
            }
        case "getIdentityFrameDataURL":
            if let fid = body["frameId"] as? String,
               let data = IdentityFrameStore.shared.frameData(fid) {
                let b64 = data.base64EncodedString()
                callback(["action": "getIdentityFrameDataURL", "ok": true,
                          "dataURL": "data:image/png;base64," + b64])
            } else {
                callback(["action": "getIdentityFrameDataURL", "ok": false])
            }
        case "previewIdentityFrame":
            if let fid = body["frameId"] as? String, let presenter = presenter {
                let vc = IdentityFramePreview(frameID: fid)
                let nav = UINavigationController(rootViewController: vc)
                nav.modalPresentationStyle = .formSheet
                nav.navigationBar.tintColor = UIColor(red: 0.788, green: 0.663, blue: 0.388, alpha: 1)
                presenter.present(nav, animated: true)
                callback(["action": "previewIdentityFrame", "ok": true])
            }
        case "purgeAll":
            // 全清：影像沙箱 + 身份帧映射 + 导出副本 + WebView 持久数据。
            // 登记册本体由 Web 层 /api/store/reset 负责，二者配合完成彻底清除。
            SecureMediaVault.shared.removeAll()
            AppConfig.purgeWebViewData {
                self.callback(["action": "purgeAll", "ok": true])
            }
        case "say":
            if let text = body["text"] as? String {
                InspectorVoice.shared.say(text, force: true)
            }
            callback(["action": "say", "ok": true])
        case "saySequence":
            if let lines = body["lines"] as? [String] {
                InspectorVoice.shared.saySequence(lines)
            }
            callback(["action": "saySequence", "ok": true])
        case "stopVoice":
            InspectorVoice.shared.stop()
            callback(["action": "stopVoice", "ok": true])
        case "setVoice":
            let on = body["on"] as? Bool ?? true
            InspectorVoice.shared.setEnabled(on)
            callback(["action": "setVoice", "ok": true, "on": on])
        // 删除能力不暴露给 WebView：任何页面脚本都不应能抹除已封存的影像。
        // 删除只在原生影像库界面由用户显式操作。
        default: break
        }
    }

    /// 把结果回传给指定的 JS Promise。调用形如：
    ///   window.vdlNative.call({action:'capture',...}).then(r => ...)
    private func callback(_ payload: [String: Any]) {
        var p = payload
        if !currentToken.isEmpty { p["_token"] = currentToken }
        guard let json = try? JSONSerialization.data(withJSONObject: p),
              let s = String(data: json, encoding: .utf8) else { return }
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .vdlNativeResult, object: nil, userInfo: ["json": s])
        }
    }

    // MARK: - 采集

    func capture(kind: SecureMediaVault.Kind, label: String,
                 note: String, mode: String) {
        guard let presenter = presenter else { return }
        self.currentKind = kind
        self.currentLabel = label
        self.currentNote = note

        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .camera
        picker.mediaTypes = mode == "photo" ? ["public.image"] : ["public.movie"]
        picker.cameraDevice = (kind == .face || kind == .fullBody ||
                               kind == .natIdentity) ? .front : .rear
        picker.videoQuality = .typeHigh
        // 不设置 videoMaximumDuration：0/未设置即由系统按存储自动继续，无时长上限。
        picker.allowsEditing = false
        picker.modalPresentationStyle = .fullScreen
        // 边拍边报：录制前确保混音会话，检查员口令可与录制同时播放。
        InspectorVoice.shared.prepareForRecording()
        lastVideoStart = Date()
        presenter.present(picker, animated: true)
    }

    /// 正脸帧独立采集：拍照 → 加密入库 → 登记为正脸帧。
    private var faceFrameSourceId: String = ""
    private func captureFaceFrame(sourceId: String) {
        guard let presenter = presenter else { return }
        faceFrameSourceId = sourceId
        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image"]
        picker.cameraDevice = .front
        picker.allowsEditing = false
        picker.modalPresentationStyle = .fullScreen
        presenter.present(picker, animated: true)
    }

    /// 检查员录制：准备倒计时后，录制与语音同启，语音混入视频音轨。
    func inspectRecord(kind: SecureMediaVault.Kind, label: String, note: String,
                       script: [String], prepare: Int) {
        guard let presenter = presenter else { return }
        self.currentKind = kind
        self.currentLabel = label
        self.currentNote = note

        let rec = InspectorRecorder()
        rec.script = script
        rec.prepareSeconds = max(1, min(60, prepare))
        rec.useFrontCamera = (kind == .face || kind == .fullBody ||
                              kind == .identityDisplay || kind == .natIdentity ||
                              kind == .natReading || kind == .natOath)
        rec.modalPresentationStyle = .fullScreen
        rec.onFinish = { [weak self] url, duration in
            guard let self = self else { return }
            // 身份帧不再自动截取：录完由用户在选帧器里拖动时间轴自行选定。
            self.ingest(videoURL: url, duration: duration, ext: "mp4", autoFrame: false)
        }
        rec.onCancel = { [weak self] in
            self?.callback(["action": "inspectRecord", "ok": false, "cancelled": true])
        }
        presenter.present(rec, animated: true)
    }
}

// MARK: - UIImagePickerControllerDelegate

extension MediaCaptureCoordinator: UIImagePickerControllerDelegate,
                                   UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let started = lastVideoStart ?? Date()
        let duration = Date().timeIntervalSince(started)

        if let videoURL = info[.mediaURL] as? URL {
            ingest(videoURL: videoURL, duration: duration, ext: "mp4")
        } else if let image = info[.originalImage] as? UIImage {
            if !faceFrameSourceId.isEmpty {
                // 正脸帧独立采集分支
                if let data = image.jpegData(compressionQuality: 0.92) {
                    let id = IdentityFrameStore.shared.registerFaceImage(
                        data: data, sourceId: faceFrameSourceId)
                    callback(["action": "captureFaceFrame", "ok": id != nil,
                              "faceId": id ?? "", "id": id ?? ""])
                }
                faceFrameSourceId = ""
            } else if let data = image.jpegData(compressionQuality: 0.92) {
                ingest(data: data, duration: 0, ext: "jpg")
            }
        }
        picker.dismiss(animated: true)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        let wasFace = !faceFrameSourceId.isEmpty
        faceFrameSourceId = ""
        picker.dismiss(animated: true)
        callback(["action": wasFace ? "captureFaceFrame" : "capture",
                  "ok": false, "cancelled": true])
    }

    private func ingest(videoURL: URL, duration: Double, ext: String, autoFrame: Bool = false) {
        do {
            let asset = try SecureMediaVault.shared.storeStream(
                plainFile: videoURL, kind: currentKind, label: currentLabel,
                duration: duration, note: currentNote)
            // 原始明文立即删除，不进照片库、不留缓存。
            try? FileManager.default.removeItem(at: videoURL)
            var frameId: String? = nil
            if autoFrame, let fid = try? IdentityFrameStore.shared.extract(from: asset.id) {
                frameId = fid
            }
            var payload: [String: Any] = ["action": "capture", "ok": true, "id": asset.id,
                      "kind": asset.kind.rawValue, "label": asset.label,
                      "byteCount": asset.byteCount]
            if let fid = frameId { payload["frameId"] = fid }
            callback(payload)
        } catch {
            try? FileManager.default.removeItem(at: videoURL)
            callback(["action": "capture", "ok": false,
                      "error": error.localizedDescription])
        }
    }

    private func ingest(data: Data, duration: Double, ext: String) {
        do {
            let asset = try SecureMediaVault.shared.store(
                data: data, ext: ext, kind: currentKind, label: currentLabel,
                duration: duration, note: currentNote)
            callback(["action": "capture", "ok": true, "id": asset.id,
                      "kind": asset.kind.rawValue, "label": asset.label,
                      "byteCount": asset.byteCount])
        } catch {
            callback(["action": "capture", "ok": false,
                      "error": error.localizedDescription])
        }
    }
}

extension Notification.Name {
    static let vdlNativeResult = Notification.Name("vdl.native.result")
}
