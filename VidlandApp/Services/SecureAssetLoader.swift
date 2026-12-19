import Foundation
import AVFoundation
import UniformTypeIdentifiers

/// 流式解密资源加载器：AVPlayer 以 `vdlsecure://<assetId>` 请求影像，
/// 本类按字节区间从加密沙箱解密后直接喂给播放器。
///
/// 关键安全性质：整个播放过程明文只在内存中逐块存在，
/// 不写临时文件、不进照片库、不经网络、不留缓存。
final class SecureAssetLoader: NSObject, AVAssetResourceLoaderDelegate {

    static let scheme = "vdlsecure"

    private let assetId: String
    private let vault = SecureMediaVault.shared
    private let workQueue = DispatchQueue(label: "vdl.secure.loader.work", qos: .userInitiated)

    init(assetId: String) { self.assetId = assetId }

    /// 用沙箱里记录的真实扩展名构造 URL，避免 .m4v/.mp4 不一致导致
    /// AVPlayer 按错误类型解析而卡在加载态。
    private var streamURL: URL {
        let ext = vault.asset(assetId)?.ext ?? "mp4"
        return URL(string: "\(SecureAssetLoader.scheme)://\(assetId)/stream.\(ext)")!
    }

    /// 构造安全 AVAsset：明文只在解密回调内存中，不落临时文件。
    /// 供 AVAssetImageGenerator 截帧与 AVPlayer 播放共用。
    func makeAsset() -> AVAsset {
        let av = AVURLAsset(url: streamURL)
        av.resourceLoader.setDelegate(self, queue: DispatchQueue(label: "vdl.secure.loader"))
        return av
    }

    /// 构造播放用的 AVPlayer。调用方必须强引用返回的 loader，
    /// 否则资源加载器被释放、播放会失败。
    func makePlayer() -> AVPlayer {
        let av = AVURLAsset(url: streamURL)
        av.resourceLoader.setDelegate(self, queue: DispatchQueue(label: "vdl.secure.loader"))
        return AVPlayer(playerItem: AVPlayerItem(asset: av))
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard let url = loadingRequest.request.url,
              url.scheme == SecureAssetLoader.scheme,
              let host = url.host, host == assetId else { return false }
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.fulfill(loadingRequest)
        }
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        didCancel loadingRequest: AVAssetResourceLoadingRequest) {}

    private func fulfill(_ request: AVAssetResourceLoadingRequest) {
        guard !request.isCancelled, let a = vault.asset(assetId) else {
            request.finishLoading(with: NSError(domain: "Vault", code: 1))
            return
        }
        if let info = request.contentInformationRequest {
            info.isByteRangeAccessSupported = true
            info.contentLength = Int64(a.byteCount)
            // 明确给出 UTI，AVPlayer 不再依赖 URL 扩展名猜测类型。
            info.contentType = UTType(filenameExtension: a.ext)?.identifier
                ?? (a.ext == "jpg" ? "public.jpeg" : "public.mpeg-4")
        }
        if let data = request.dataRequest {
            let offset = max(0, Int(data.currentOffset))
            let requested = data.requestedLength
            let length = requested == Int.max ? a.byteCount - offset : requested
            do {
                let plain = try vault.decryptRange(assetId, offset: offset, length: length)
                if !request.isCancelled { data.respond(with: plain) }
            } catch {
                request.finishLoading(with: error)
                return
            }
        }
        if !request.isCancelled { request.finishLoading() }
    }
}
