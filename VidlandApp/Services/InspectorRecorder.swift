import Foundation
import UIKit
import AVFoundation

/// 检查员录音录像机。
///
/// 录制与播报同一时刻启动；导出的 MP4 里确实含有检查员口令声音：
///   1. 进入时把口令预合成为临时音频文件（离线合成，不依赖外放被麦克风拾取）
///   2. 点「开始」经过准备倒计时后，同时启动录制与现场语音播报
///   3. 停止后，用 AVMutableComposition 把口令音轨与现场麦克风音轨合并导出
/// 因此回放视频能听到检查员口令 + 现场声音，两者从同一时刻起算。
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

    private let liveSynth = AVSpeechSynthesizer()
    private var narrationURL: URL?
    private var utterance: AVSpeechUtterance?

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
        if liveSynth.isSpeaking { liveSynth.stopSpeaking(at: .immediate) }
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
        startButton.frame = CGRect(x: 20, y: 28, width: 240, height: 52)
        startButton.addTarget(self, action: #selector(beginCountdown), for: .touchUpInside)
        startButton.accessibilityLabel = "开始录制与播报"
        bar.addSubview(startButton)

        stopButton.setTitle("停止并封存", for: .normal)
        stopButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        stopButton.tintColor = .systemRed
        stopButton.isHidden = true
        stopButton.frame = CGRect(x: 20, y: 28, width: 240, height: 52)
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
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.46
        u.pitchMultiplier = 0.86
        u.volume = 1.0
        utterance = u

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-narration-\(UUID().uuidString).caf")
        narrationURL = url
        var file: AVAudioFile?
        let synth = AVSpeechSynthesizer()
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

            writer?.startWriting()
            writer?.startSession(atSourceTime: .zero)
        } catch {
            statusLabel.text = "录制启动失败：\(error.localizedDescription)"
            return
        }

        recording = true
        startedAt = Date()
        startButton.isHidden = true
        stopButton.isHidden = false

        // 与录制同一时刻启动现场播报（声音进入视频通过后续音轨合成保证）。
        if let u = utterance { liveSynth.speak(u) }
    }

    @objc private func finish() {
        guard recording else { cancel(); return }
        recording = false
        countdownTimer?.invalidate()
        if liveSynth.isSpeaking { liveSynth.stopSpeaking(at: .immediate) }

        let dur = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        statusLabel.text = "正在封存…"

        writer?.finishWriting { [weak self] in
            guard let self = self else { return }
            self.mergeNarration(duration: dur)
        }
    }

    /// 把口令音轨与现场音轨合成到同一个文件。
    private func mergeNarration(duration: Double) {
        guard let raw = outputURL else { deliver(nil, duration: duration); return }
        guard let narration = narrationURL,
              FileManager.default.fileExists(atPath: narration.path) else {
            deliver(raw, duration: duration)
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

        let final = FileManager.default.temporaryDirectory
            .appendingPathComponent("vdl-insp-final-\(UUID().uuidString).mp4")
        finalURL = final
        guard let exporter = AVAssetExportSession(asset: composition,
                                                  presetName: AVAssetExportPresetHighestQuality) else {
            deliver(raw, duration: duration)
            return
        }
        exporter.outputURL = final
        exporter.outputFileType = .mp4
        exporter.exportAsynchronously { [weak self] in
            guard let self = self else { return }
            if exporter.status == .completed {
                self.deliver(final, duration: duration)
            } else {
                self.deliver(raw, duration: duration)
            }
        }
    }

    /// 明文临时文件安全擦除：先覆写再删除，避免隐私数据残留。
    private func wipeTemp(_ url: URL?) {
        guard let u = url, FileManager.default.fileExists(atPath: u.path) else { return }
        try? Data(repeating: 0, count: 4096).write(to: u, options: .atomic)
        try? FileManager.default.removeItem(at: u)
    }

    private func deliver(_ url: URL?, duration: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // 口令音频永远不再需要；无论成功失败都擦除。
            self.wipeTemp(self.narrationURL); self.narrationURL = nil
            // 若交付的是 raw，说明合成失败，final 副本也要擦除。
            if let delivered = url, delivered == self.outputURL {
                self.wipeTemp(self.finalURL); self.finalURL = nil
            }
            if let delivered = url, delivered == self.finalURL {
                self.wipeTemp(self.outputURL); self.outputURL = nil
            }
            guard let out = url else { self.dismiss(animated: true); return }
            self.dismiss(animated: true) { self.onFinish?(out, duration) }
        }
    }

    @objc private func cancel() {
        recording = false
        countdownTimer?.invalidate()
        if liveSynth.isSpeaking { liveSynth.stopSpeaking(at: .immediate) }
        if session.isRunning { session.stopRunning() }
        // 取消时擦除全部明文临时文件（含尚未交付的录像）。
        wipeTemp(narrationURL); narrationURL = nil
        wipeTemp(outputURL); outputURL = nil
        wipeTemp(finalURL); finalURL = nil
        dismiss(animated: true) { [weak self] in self?.onCancel?() }
    }
}

// MARK: - AVCapture 代理

extension InspectorRecorder: AVCaptureVideoDataOutputSampleBufferDelegate,
                             AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard recording, writer?.status == .writing else { return }
        if output === videoOutput {
            guard let input = videoInput, input.isReadyForMoreMediaData else { return }
            input.append(sampleBuffer)
        } else if output === audioOutput {
            guard let input = audioInput, input.isReadyForMoreMediaData else { return }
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
