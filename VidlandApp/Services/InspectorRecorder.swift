import Foundation
import UIKit
import AVFoundation

/// 检查员录音录像机。
///
/// 录制与播报同一时刻启动；导出的 MP4 里确实含有检查员口令声音：
///   1. 进入时把口令预合成为临时音频文件（离线合成，不依赖外放被麦克风拾取）
///   2. 点「开始」经过准备倒计时后，同时启动录制与现场语音播报
///   3. 停止后，用 AVMutableComposition 把口令音轨与现场麦克风音轨合并导出
///
/// 生产级健壮性（本轮修复）：
///   - AVAssetWriter 用「第一帧时间戳」startSession，不再用 .zero。
///     旧写法在相机单调时钟下会让 writer 判定缺失数十万秒数据 → status=failed
///     → finishWriting 的 completion 永不回调 → 永远停在「正在封存…」。
///   - finishWriting / AVAssetExportSession 均带 watchdog 兜底，任何一步静默失败
///     都会在超时后强制交付已录制内容，绝不把用户卡在封存界面。
///   - deliver 幂等且「先回调业务、后 dismiss」，不依赖 dismiss 的 completion，
///     保证影像一定入库、影像库一定能看到。
///   - 交付前校验文件有效性，空文件不会入库污染影像库。
final class InspectorRecorder: UIViewController {

    var script: [String] = []
    var prepareSeconds: Int = 3
    var useFrontCamera: Bool = true
    var onFinish: ((URL, Double) -> Void)?
    var onCancel: (() -> Void)?

    private let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var writer: AVAssetWriter?
    private let writerQueue = DispatchQueue(label: "vdl.inspector.writer", qos: .userInitiated)

    private var narrationSynth: AVSpeechSynthesizer?   // 强引用，保证 write 回调完成
    private var narrationURL: URL?

    private var preview = AVCaptureVideoPreviewLayer()
    private var statusLabel = UILabel()
    private var startButton = UIButton(type: .system)
    private var stopButton = UIButton(type: .system)
    private var countdown: Int = 0
    private var countdownTimer: Timer?
    private var recording = false
    private var startedAt: Date?
    private var outputURL: URL?
    private var finalURL: URL?
    private var micConnected = false

    // MARK: - 健壮性状态
    private var sessionStarted = false     // writer 是否已用首帧时间戳 startSession
    private var finalizing = false
    private var delivered = false
    private var watchdog: DispatchWorkItem?
    private var exporter: AVAssetExportSession?   // 强引用，保证导出 completion 回调

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(hex: 0x081626)
        setupCamera()
        setupUI()
        prepareNarration()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        countdownTimer?.invalidate()
        if session.isRunning { session.stopRunning() }
        InspectorVoice.shared.stop()
        // 被强制下滑/系统退出且尚未交付时，通知 JS 侧解除等待，避免 Promise 永久挂起。
        if !delivered {
            delivered = true
            wipeTemp(narrationURL); narrationURL = nil
            wipeTemp(outputURL); outputURL = nil
            wipeTemp(finalURL); finalURL = nil
            onCancel?()
        }
    }

    // MARK: - 相机

    private func setupCamera() {
        session.sessionPreset = .high
        let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video,
                                          position: useFrontCamera ? .front : .back)
        if let cam, let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input) {
            session.addInput(input)
        }
        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic), session.canAddInput(input) {
            session.addInput(input)
            micConnected = true
        }
        videoOutput.setSampleBufferDelegate(self, queue: writerQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        audioOutput.setSampleBufferDelegate(self, queue: writerQueue)
        if micConnected, session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }

        preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.insertSublayer(preview, at: 0)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
    }

    // MARK: - 界面

    private func setupUI() {
        let close = UIButton(type: .system)
        close.setTitle("取消", for: .normal)
        close.setTitleColor(.white, for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        close.frame = CGRect(x: 14, y: 12, width: 70, height: 44)
        close.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        close.accessibilityLabel = "取消录制"
        view.addSubview(close)

        statusLabel.text = "准备中 · 检查员口令载入"
        statusLabel.textColor = UIColor(hex: 0xE8DCC0)
        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            statusLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 56)
        ])

        let bar = UIView()
        bar.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 108)
        ])

        startButton.setTitle("开始（准备 \(prepareSeconds) 秒）", for: .normal)
        startButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        startButton.tintColor = UIColor(hex: 0xC9A763)
        startButton.frame = CGRect(x: 20, y: 28, width: 250, height: 52)
        startButton.addTarget(self, action: #selector(beginCountdown), for: .touchUpInside)
        startButton.accessibilityLabel = "开始录制与播报"
        bar.addSubview(startButton)

        stopButton.setTitle("停止并封存", for: .normal)
        stopButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        stopButton.tintColor = .systemRed
        stopButton.isHidden = true
        stopButton.frame = CGRect(x: 20, y: 28, width: 250, height: 52)
        stopButton.addTarget(self, action: #selector(finish), for: .touchUpInside)
        stopButton.accessibilityLabel = "停止录制"
        bar.addSubview(stopButton)
    }

    // MARK: - 口令预合成（写到临时音频文件）

    private func prepareNarration() {
        let text = script.joined(separator: "。")
        guard !text.isEmpty else {
            statusLabel.text = "口令为空 · 点开始后仅录制现场声音"
            return
        }
        // 预合成专用 utterance：只用于 write 生成 CAF 音轨，绝不拿去现场 speak。
        // 现场播报另走 InspectorVoice.shared（独立引擎 + 已配置的混音会话），
        // 同一个 utterance 被两个 synthesizer 使用会导致现场完全无声。
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.46
        u.pitchMultiplier = 0.86
        u.volume = 1.0

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-narration-\(UUID().uuidString).caf")
        narrationURL = url

        // 强引用 synthesizer，否则 write 的异步回调会因对象释放而中断，
        // 生成不完整/空的 CAF，导致后续合成失败。
        let synth = AVSpeechSynthesizer()
        narrationSynth = synth
        var file: AVAudioFile?
        synth.write(u) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if file == nil { file = try? AVAudioFile(forWriting: url, settings: pcm.format.settings) }
            try? file?.write(from: pcm)
        }
        statusLabel.text = "口令已载入 · 点开始后 \(prepareSeconds) 秒，录制与播报同步启动"
    }

    // MARK: - 倒计时与录制

    @objc private func beginCountdown() {
        guard !recording else { return }
        countdown = prepareSeconds
        startButton.isEnabled = false
        statusLabel.text = "准备 \(countdown) 秒…"
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            self.countdown -= 1
            if self.countdown > 0 {
                self.statusLabel.text = "准备 \(self.countdown) 秒…"
            } else {
                t.invalidate()
                self.statusLabel.text = "录制中 · 检查员正在播报"
                self.startRecording()
            }
        }
    }

    private func startRecording() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-insp-\(UUID().uuidString).mp4")
        outputURL = url

        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let vs: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: 1280,
                AVVideoHeightKey: 720,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_500_000]
            ]
            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: vs)
            videoInput?.expectsMediaDataInRealTime = true
            if let v = videoInput, writer?.canAdd(v) == true { writer?.add(v) }

            let asettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96000
            ]
            audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: asettings)
            audioInput?.expectsMediaDataInRealTime = true
            if let a = audioInput, micConnected, writer?.canAdd(a) == true { writer?.add(a) }

            // 关键修复：只 startWriting，不 startSession。
            // startSession 必须用第一帧的真实 PTS，见 captureOutput。
            writer?.startWriting()
            if writer?.status != .writing {
                statusLabel.text = "录制启动失败，请重试"
                forceDeliver(nil)
                return
            }
        } catch {
            statusLabel.text = "录制启动失败：\(error.localizedDescription)"
            forceDeliver(nil)
            return
        }

        recording = true
        sessionStarted = false
        startedAt = nil
        startButton.isHidden = true
        stopButton.isHidden = false

        // 与录制同一时刻启动现场播报。
        // 用 InspectorVoice.shared 而非独立 liveSynth：它的音频会话是
        // .playAndRecord + .mixWithOthers + .defaultToSpeaker，录制时不会被掐断。
        // 重新激活会话后再播，确保相机启动后仍可出声。
        InspectorVoice.shared.prepareForRecording()
        if !script.isEmpty {
            InspectorVoice.shared.saySequence(script)
        }
    }

    /// 停止并封存。任何路径都必须走到 deliver，绝不把用户卡在「正在封存…」。
    @objc private func finish() {
        guard recording, !finalizing else { return }
        finalizing = true
        recording = false
        countdownTimer?.invalidate()
        stopButton.isEnabled = false
        InspectorVoice.shared.stop()

        let dur = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        statusLabel.text = "正在封存…"

        // 兜底 watchdog：无论下面的异步链是否回调，都会在超时后强制交付。
        scheduleWatchdog(duration: dur)

        guard let writer = writer, writer.status == .writing, sessionStarted else {
            // 没有有效帧（相机权限未开 / session 未起来），直接按取消处理，不入库空文件。
            forceDeliver(nil)
            return
        }

        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        writer.finishWriting { [weak self] in
            guard let self = self else { return }
            if writer.status == .completed {
                self.mergeNarration(duration: dur)
            } else {
                // writer 失败：降级交付原始文件（AVAssetWriter 已写完的部分仍可播放）。
                self.forceDeliver(self.outputURL, duration: dur)
            }
        }
    }

    private func scheduleWatchdog(duration: Double) {
        watchdog?.cancel()
        let wait = max(20.0, duration + 20.0)
        let w = DispatchWorkItem { [weak self] in
            guard let self = self, self.finalizing, !self.delivered else { return }
            self.statusLabel.text = "封存耗时较长 · 正在保存已录制内容"
            self.forceDeliver(self.finalURL ?? self.outputURL, duration: duration)
        }
        watchdog = w
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: w)
    }

    /// 把口令音轨与现场音轨合成到同一个文件。失败一律降级交付 raw。
    private func mergeNarration(duration: Double) {
        guard let raw = outputURL else { forceDeliver(nil, duration: duration); return }
        guard let narration = narrationURL,
              FileManager.default.fileExists(atPath: narration.path),
              fileSize(narration) > 1024 else {
            forceDeliver(raw, duration: duration)   // 口令文件无效 → 交付纯现场录像
            return
        }

        let composition = AVMutableComposition()
        let asset = AVAsset(url: raw)
        let range = CMTimeRange(start: .zero, duration: asset.duration)

        if let vt = asset.tracks(withMediaType: .video).first,
           let ct = composition.addMutableTrack(withMediaType: .video,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? ct.insertTimeRange(range, of: vt, at: .zero)
        }
        if let at = asset.tracks(withMediaType: .audio).first,
           let ct = composition.addMutableTrack(withMediaType: .audio,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? ct.insertTimeRange(range, of: at, at: .zero)
        }
        let narrAsset = AVAsset(url: narration)
        if let nt = narrAsset.tracks(withMediaType: .audio).first,
           let ct = composition.addMutableTrack(withMediaType: .audio,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) {
            let n = CMTimeRange(start: .zero,
                                duration: CMTimeMinimum(narrAsset.duration, asset.duration))
            try? ct.insertTimeRange(n, of: nt, at: .zero)
        }
        guard composition.tracks(withMediaType: .video).first != nil else {
            forceDeliver(raw, duration: duration)
            return
        }

        let final = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-insp-final-\(UUID().uuidString).mp4")
        finalURL = final
        guard let exp = AVAssetExportSession(asset: composition,
                                             presetName: AVAssetExportPresetHighestQuality) else {
            forceDeliver(raw, duration: duration)
            return
        }
        exporter = exp
        exp.outputURL = final
        exp.outputFileType = .mp4
        exp.exportAsynchronously { [weak self] in
            guard let self = self else { return }
            if exp.status == .completed, self.fileSize(final) > 2048 {
                self.forceDeliver(final, duration: duration)
            } else {
                self.forceDeliver(raw, duration: duration)
            }
        }
    }

    private func fileSize(_ url: URL) -> Int64 {
        let v = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        return v?.int64Value ?? 0
    }

    /// 明文临时文件安全擦除：先覆写再删除。
    private func wipeTemp(_ url: URL?) {
        guard let u = url, FileManager.default.fileExists(atPath: u.path) else { return }
        try? Data(repeating: 0, count: 4096).write(to: u, options: .atomic)
        try? FileManager.default.removeItem(at: u)
    }

    /// 唯一交付出口：幂等；先回调业务入库，再 dismiss。
    private func forceDeliver(_ url: URL?, duration: Double = 0) {
        guard !delivered else { return }
        delivered = true
        watchdog?.cancel(); watchdog = nil
        finalizing = false
        exporter = nil

        // 校验有效文件：小于 2KB 视为空录制，不入库。
        var usable: URL? = url
        if let u = url, fileSize(u) < 2048 { usable = nil }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.narrationSynth?.stopSpeaking(at: .immediate)
            self.narrationSynth = nil
            self.wipeTemp(self.narrationURL); self.narrationURL = nil

            if let out = usable {
                if out == self.outputURL {
                    self.wipeTemp(self.finalURL); self.finalURL = nil
                } else if out == self.finalURL {
                    self.wipeTemp(self.outputURL); self.outputURL = nil
                }
                // 关键：先触发入库，再关闭界面。不依赖 dismiss 的 completion。
                self.onFinish?(out, duration)
            } else {
                self.wipeTemp(self.outputURL); self.outputURL = nil
                self.wipeTemp(self.finalURL); self.finalURL = nil
                self.onCancel?()
            }
            self.dismiss(animated: true)
        }
    }

    @objc private func cancel() {
        if finalizing { return }   // 封存中忽略取消，避免中断交付
        countdownTimer?.invalidate()
        InspectorVoice.shared.stop()
        if session.isRunning { session.stopRunning() }
        forceDeliver(nil)
    }
}

// MARK: - AVCapture 代理

extension InspectorRecorder: AVCaptureVideoDataOutputSampleBufferDelegate,
                             AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard recording, let writer = writer, writer.status == .writing else { return }

        if output === videoOutput {
            guard let input = videoInput, input.isReadyForMoreMediaData else { return }
            if !sessionStarted {
                let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                guard pts.isValid, pts.value != 0 else { return }
                // 关键修复：用第一帧的真实时间戳建立时间轴。
                writer.startSession(atSourceTime: pts)
                sessionStarted = true
                startedAt = Date()
            }
            input.append(sampleBuffer)
        } else if output === audioOutput {
            guard sessionStarted, let input = audioInput, input.isReadyForMoreMediaData else { return }
            input.append(sampleBuffer)
        }
    }
}

// MARK: - 颜色

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
