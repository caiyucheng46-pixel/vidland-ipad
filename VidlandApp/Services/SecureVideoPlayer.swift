import Foundation
import UIKit
import AVFoundation
import AVKit

/// 管理端审核申请时全屏播放加密影像。
/// 走 SecureAssetLoader 内存流式解密，明文不落盘、不进照片库、不经网络。
final class SecureVideoPlayer: UIViewController {

    private let assetId: String
    private let loader: SecureAssetLoader
    private let player = AVPlayer()
    private var playerLayer: AVPlayerLayer?
    private var statusObs: NSKeyValueObservation?
    private let statusLabel = UILabel()

    init(assetId: String) {
        self.assetId = assetId
        self.loader = SecureAssetLoader(assetId: assetId)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: 0x081626)
        title = "影像核验"

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "关闭", style: .plain, target: self, action: #selector(close))

        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
        playerLayer = layer

        let item = AVPlayerItem(asset: loader.makeAsset())
        player.replaceCurrentItem(with: item)
        statusObs = item.observe(\.status, options: [.initial, .new]) { [weak self] it, _ in
            guard let self = self else { return }
            if it.status == .failed {
                self.statusLabel.text = "播放失败：\(it.error?.localizedDescription ?? "未知错误")"
                self.statusLabel.isHidden = false
            } else if it.status == .readyToPlay {
                self.statusLabel.isHidden = true
                self.player.play()
            }
        }

        statusLabel.textColor = UIColor(hex: 0xE8DCC0)
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer?.frame = view.bounds
    }

    @objc private func close() {
        player.pause()
        statusObs?.invalidate(); statusObs = nil
        dismiss(animated: true)
    }

    deinit {
        statusObs?.invalidate()
        player.pause()
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
