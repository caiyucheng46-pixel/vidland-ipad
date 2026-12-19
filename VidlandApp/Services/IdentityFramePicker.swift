import Foundation
import UIKit
import AVFoundation

/// 身份帧手动选取器。
/// 播放加密沙箱里的展示视频（经 SecureAssetLoader 内存流式解密，不落明文），
/// 用户拖动时间轴定位到想要的画面，分别截取「正脸帧」与「全身帧」，
/// 截帧由 IdentityFrameStore 即时 AES-256-GCM 加密入库。
final class IdentityFramePicker: UIViewController {

    private let videoId: String
    private let loader: SecureAssetLoader
    private let player = AVPlayer()
    private var playerLayer: AVPlayerLayer?
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private let faceBtn = UIButton(type: .system)
    private let bodyBtn = UIButton(type: .system)
    private let doneBtn = UIButton(type: .system)
    private let statusLabel = UILabel()
    private var duration: Double = 0
    private var timeObserver: NSKeyValueObservation?
    private var faceID: String?
    private var bodyID: String?

    var onDone: ((_ faceID: String?, _ bodyID: String?) -> Void)?

    init(videoId: String) {
        self.videoId = videoId
        self.loader = SecureAssetLoader(assetId: videoId)
        super.init(nibName: nil, bundle: nil)
        let sel = IdentityFrameStore.shared.selectedFrames(for: videoId)
        self.faceID = sel.face
        self.bodyID = sel.body
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: 0x081626)
        title = "选取身份帧"

        let done = UIBarButtonItem(title: "完成", style: .done, target: self,
                                   action: #selector(finishPicker))
        done.tintColor = UIColor(hex: 0xC9A763)
        navigationItem.rightBarButtonItem = done

        // 视频层：内存解密播放，明文不落盘。
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
        playerLayer = layer

        let asset = loader.makeAsset()
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)

        statusLabel.textColor = UIColor(hex: 0xE8DCC0)
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        timeLabel.textColor = .white
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        timeLabel.textAlignment = .center
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(timeLabel)

        slider.minimumTrackTintColor = UIColor(hex: 0xC9A763)
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.3)
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.addTarget(self, action: #selector(scrub), for: .valueChanged)
        view.addSubview(slider)

        let bar = UIView()
        bar.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)

        faceBtn.setTitle("设为正脸帧", for: .normal)
        faceBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        faceBtn.tintColor = UIColor(hex: 0xC9A763)
        faceBtn.addTarget(self, action: #selector(captureFace), for: .touchUpInside)
        faceBtn.accessibilityLabel = "将当前画面设为正脸帧"
        bar.addSubview(faceBtn)

        bodyBtn.setTitle("设为全身帧", for: .normal)
        bodyBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        bodyBtn.tintColor = .systemRed
        bodyBtn.addTarget(self, action: #selector(captureBody), for: .touchUpInside)
        bodyBtn.accessibilityLabel = "将当前画面设为全身帧"
        bar.addSubview(bodyBtn)

        doneBtn.setTitle("完成并返回", for: .normal)
        doneBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        doneBtn.tintColor = .white
        doneBtn.addTarget(self, action: #selector(finishPicker), for: .touchUpInside)
        bar.addSubview(doneBtn)

        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            statusLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),

            timeLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            timeLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            timeLabel.bottomAnchor.constraint(equalTo: slider.topAnchor, constant: -8),

            slider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            slider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            slider.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -14),

            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 120)
        ])

        let pad: CGFloat = 14
        let gap: CGFloat = 10
        let w = (view.bounds.width - pad * 2 - gap) / 2
        faceBtn.frame = CGRect(x: pad, y: 14, width: w, height: 46)
        bodyBtn.frame = CGRect(x: pad + w + gap, y: 14, width: w, height: 46)
        doneBtn.frame = CGRect(x: pad, y: 68, width: view.bounds.width - pad * 2, height: 40)

        // 解码失败提示，避免停在黑屏。
        timeObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] it, _ in
            guard let self = self else { return }
            if it.status == .failed {
                self.statusLabel.text = "视频载入失败：\(it.error?.localizedDescription ?? "未知错误")"
            } else if it.status == .readyToPlay {
                self.duration = CMTimeGetSeconds(it.duration)
                self.slider.maximumValue = Float(max(0, self.duration))
                self.statusLabel.text = "拖动时间轴到想要的画面，分别设为正脸帧与全身帧。"
                self.refreshStatus()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer?.frame = view.bounds
    }

    private func currentTime() -> Double {
        Double(slider.value)
    }

    @objc private func scrub() {
        let t = CMTime(value: Int64(currentTime() * 600), timescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
        timeLabel.text = String(format: "%.1f / %.1f 秒", currentTime(), duration)
    }

    private func refreshStatus() {
        let f = faceID != nil ? "已选" : "未选"
        let b = bodyID != nil ? "已选" : "未选"
        statusLabel.text = "正脸帧：\(f) · 全身帧：\(b)\n拖动时间轴到想要的画面，再点下方按钮截取。"
    }

    private func capture(role: String) {
        player.pause()
        statusLabel.text = "正在截取并加密…"
        do {
            let id = try IdentityFrameStore.shared.captureFrame(
                from: videoId, at: currentTime(), role: role)
            if role == "face" { faceID = id } else { bodyID = id }
            refreshStatus()
        } catch {
            statusLabel.text = "截取失败：\(error.localizedDescription)"
        }
    }

    @objc private func captureFace() { capture(role: "face") }
    @objc private func captureBody() { capture(role: "body") }

    @objc private func finishPicker() {
        if let o = timeObserver { o.invalidate(); timeObserver = nil }
        player.pause()
        onDone?(faceID, bodyID)
        dismiss(animated: true)
    }

    deinit {
        if let o = timeObserver { o.invalidate() }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
