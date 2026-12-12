import Foundation
import AVFoundation

/// 检查员语音。单人运行时由本机合成检查员口令，制造在场感。
/// 使用系统 AVSpeechSynthesizer，无网络、不采集声音、不上传任何数据。
/// 语速与音高固定为低沉、平稳、公务播报风格。
final class InspectorVoice {

    static let shared = InspectorVoice()

    private let synth = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var enabled = true
    private var queue: [String] = []
    private var speaking = false
    private var lastSpoken: String = ""

    private init() {
        // 边拍边报：把音频会话配置为可同时播放与录音，
        // 否则系统相机录制会抢占会话，检查员语音会被掐断。
        try? AVAudioSession.sharedInstance().setCategory(
            .playAndRecord,
            mode: .videoRecording,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
    }

    /// 相机即将开始录制时调用：重新激活混音会话，避免 TTS 被录音打断。
    func prepareForRecording() {
        try? AVAudioSession.sharedInstance().setCategory(
            .playAndRecord,
            mode: .videoRecording,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
    }

    func setEnabled(_ on: Bool) {
        lock.lock()
        enabled = on
        if !on { queue.removeAll(); synth.stopSpeaking(at: .immediate) }
        lock.unlock()
    }

    func isEnabled() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return enabled
    }

    /// 播报一句检查员口令。同一句在短时间内不重复播报。
    func say(_ text: String, force: Bool = false) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        lock.lock()
        guard enabled else { lock.unlock(); return }
        if !force && clean == lastSpoken { lock.unlock(); return }
        lastSpoken = clean
        queue.append(clean)
        let shouldStart = !speaking
        speaking = true
        lock.unlock()
        if shouldStart { pump() }
    }

    /// 连续播报一串口令（按顺序，不插队）。
    func saySequence(_ lines: [String]) {
        guard !lines.isEmpty else { return }
        lock.lock()
        guard enabled else { lock.unlock(); return }
        queue.append(contentsOf: lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        let shouldStart = !speaking
        speaking = true
        lock.unlock()
        if shouldStart { pump() }
    }

    func stop() {
        lock.lock()
        queue.removeAll()
        speaking = false
        lock.unlock()
        synth.stopSpeaking(at: .immediate)
    }

    private func pump() {
        lock.lock()
        guard enabled, !queue.isEmpty else {
            speaking = false
            lock.unlock()
            return
        }
        let line = queue.removeFirst()
        lock.unlock()

        let u = AVSpeechUtterance(string: line)
        // 优先中文声音；系统无中文时回退到默认声音并保留文字。
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN") ?? AVSpeechSynthesisVoice(language: "zh")
        u.rate = 0.46          // 慢速、清晰、公务口吻
        u.pitchMultiplier = 0.86
        u.volume = 1.0
        u.preUtteranceDelay = 0.12
        u.postUtteranceDelay = 0.35
        synth.speak(u)
    }

    /// 检查员固定话术：用于安检逐步播报。
    enum Cue {
        static func checkpoint(index: Int, total: Int, title: String) -> String {
            "第 \(index) 项，共 \(total) 项。\(title)。请执行。"
        }
        static let attest = "确认无误后，勾选确认项。检查员等待。"
        static let abort = "程序终止。请留在原位，等待指令。"
        static let complete = "全部步骤完成。请保持原位，等待归档。"
        static let face = "面部确认。正视镜头，保持不动。"
        static let fullBody = "全身确认。按口令完成动作，全程不得遮挡。"
        static let record = "本步开始录制。请报出案号与步号。"
    }
}
