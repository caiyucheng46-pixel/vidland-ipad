import Foundation
import CryptoKit

/// 安检规程引擎，替代服务端读取 /api/protocols 的扫描与 TXT 解析。
/// 四级规程随应用内嵌，管理端编辑后写回 Application Support，保持
/// 「出厂空白由管理端自定义」的既有语义（内嵌的 TXT 即当前自定义结果）。
final class OfflineProtocols {

    static let shared = OfflineProtocols()

    static let levels = ["R", "Z", "A", "M"]
    static let langs = ["en", "es", "fr", "zh", "zht", "ru"]

    struct Step {
        var title: [String: String] = [:]
        var detail: [String: String] = [:]
        var json: [String: Any] {
            ["title": title, "detail": detail]
        }
    }

    private let lock = NSLock()
    private var cache: [String: [Step]] = [:]
    private let dir: URL

    init() {
        let base = OfflineStore.defaultContainer()
        self.dir = base.appendingPathComponent("protocols", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        seedIfNeeded()
        parseAllLocked()
    }

    private func seedIfNeeded() {
        guard let bundleDir = Bundle.main.url(forResource: "Protocols", withExtension: nil) else { return }
        for name in ["R.txt", "Z.txt", "A.txt", "M.txt"] {
            let target = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) { continue }
            if let src = try? Data(contentsOf: bundleDir.appendingPathComponent(name)) {
                try? src.write(to: target, options: .atomic)
            }
        }
    }

    private func parseAllLocked() {
        cache = [:]
        for lv in OfflineProtocols.levels {
            cache[lv] = parse(file: dir.appendingPathComponent("\(lv).txt"))
        }
    }

    // MARK: - 对外接口

    func drafts() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        var levels: [String: Any] = [:]
        var files: [[String: Any]] = []
        var defined: [String] = []
        for lv in OfflineProtocols.levels {
            let steps = cache[lv] ?? []
            levels[lv] = steps.map { $0.json }
            files.append(["name": "\(lv).txt", "level": lv, "steps": steps.count])
            if !steps.isEmpty { defined.append(lv) }
        }
        return [
            "levels": levels,
            "files": files,
            "errors": [],
            "warnings": [],
            "folder": "protocols",
            "defined": defined,
            "rev": revisionLocked()
        ]
    }

    /// 写回某一级的步骤，并立即重解析该级。
    func write(level: String, steps: [[String: Any]]) {
        lock.lock(); defer { lock.unlock() }
        guard OfflineProtocols.levels.contains(level) else { return }
        let text = serialise(level: level, steps: steps)
        try? text.write(to: dir.appendingPathComponent("\(level).txt"),
                        atomically: true, encoding: .utf8)
        cache[level] = parse(file: dir.appendingPathComponent("\(level).txt"))
    }

    func revision() -> String {
        lock.lock(); defer { lock.unlock() }
        return revisionLocked()
    }

    private func revisionLocked() -> String {
        var hasher = SHA256()
        for lv in OfflineProtocols.levels {
            if let data = try? Data(contentsOf: dir.appendingPathComponent("\(lv).txt")) {
                hasher.update(data: data)
            }
        }
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(20))
    }

    // MARK: - TXT 解析（与 serve.py::parse_protocol_text 对齐）

    private func parse(file url: URL) -> [Step] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var steps: [Step] = []
        var cur: Step? = nil
        var lang = "zh"

        func add(_ bucket: String, _ code: String, _ value: String) {
            guard cur != nil else { return }
            if bucket == "title" {
                let old = cur!.title[code] ?? ""
                cur!.title[code] = old.isEmpty ? value : old + "\n" + value
            } else {
                let old = cur!.detail[code] ?? ""
                cur!.detail[code] = old.isEmpty ? value : old + "\n" + value
            }
        }

        func close() {
            guard var s = cur else { return }
            if !s.title.values.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { return }
            if (s.title["en"] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                s.title["en"] = firstNonEmpty(s.title)
            }
            if (s.detail["en"] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                s.detail["en"] = firstNonEmpty(s.detail)
            }
            steps.append(s)
        }

        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix(";") || (line.hasPrefix("#") && !line.hasPrefix("##")) { continue }
            if line.hasPrefix("##") {
                close()
                var s = Step()
                for k in OfflineProtocols.langs { s.title[k] = ""; s.detail[k] = "" }
                let head = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if !head.isEmpty { s.title[lang] = head }
                cur = s
                continue
            }
            guard cur != nil else { continue }
            if let code = directiveLang(line) {
                lang = code
                continue
            }
            if let (code, field, value) = fieldDirective(line) {
                add(field == "title" ? "title" : "detail", code, value)
                continue
            }
            if let (field, value) = bareDirective(line) {
                add(field == "title" ? "title" : "detail", lang, value)
                continue
            }
            add("detail", lang, line)
        }
        close()
        return steps
    }

    private func firstNonEmpty(_ d: [String: String]) -> String {
        for k in OfflineProtocols.langs { if let v = d[k], !v.isEmpty { return v } }
        return ""
    }

    private func directiveLang(_ line: String) -> String? {
        let low = line.lowercased()
        if low.hasPrefix("@lang") {
            let v = low.dropFirst("@lang".count)
                .trimmingCharacters(in: CharacterSet(charactersIn: " :="))
            return OfflineProtocols.langs.contains(v) ? v : nil
        }
        return nil
    }

    private func fieldDirective(_ line: String) -> (String, String, String)? {
        guard let at = line.firstIndex(of: "@") else { return nil }
        let rest = line[line.index(after: at)...]
        guard let colon = rest.firstIndex(of: ":") ?? rest.firstIndex(of: "：") else { return nil }
        let left = String(rest[..<colon]).trimmingCharacters(in: .whitespaces)
        let value = String(rest[rest.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        let parts = left.split(separator: ".").map(String.init)
        guard parts.count == 2 else { return nil }
        let code = parts[0].lowercased()
        guard OfflineProtocols.langs.contains(code) else { return nil }
        let f = parts[1].lowercased()
        guard f == "title" || f == "detail" || f == "标题" || f == "正文" else { return nil }
        return (code, (f == "title" || f == "标题") ? "title" : "detail", value)
    }

    private func bareDirective(_ line: String) -> (String, String)? {
        guard let colon = line.firstIndex(of: ":") ?? line.firstIndex(of: "：") else { return nil }
        let left = String(line[..<colon]).lowercased().trimmingCharacters(in: .whitespaces)
        let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        if left == "title" || left == "标题" { return ("title", value) }
        if left == "detail" || left == "正文" { return ("detail", value) }
        return nil
    }

    // MARK: - 序列化（与 serve.py::serialise_level 对齐）

    private func serialise(level: String, steps: [[String: Any]]) -> String {
        var out: [String] = [
            "# 由政务署中央登记处写入；手工修改此文件也会同步回管理端。",
            "# 每个步骤以 ## 开始，正文用 detail: / @语言.detail: 逐行写出。",
            "# 等级 \(level)",
            "@lang zh",
            ""
        ]
        for (n, raw) in steps.enumerated() {
            let title = raw["title"] as? [String: String] ?? [:]
            let detail = raw["detail"] as? [String: String] ?? [:]
            let readable = clean(title["zh"] ?? title["en"] ?? "")
            out.append("# 步骤 \(n + 1)：\(readable.first ?? "")")
            out.append("##")
            for k in OfflineProtocols.langs {
                if let v = title[k], !v.trimmingCharacters(in: .whitespaces).isEmpty {
                    for l in clean(v) { out.append("@\(k).title: \(l)") }
                }
            }
            out.append("")
            for k in OfflineProtocols.langs {
                if let v = detail[k], !v.trimmingCharacters(in: .whitespaces).isEmpty {
                    for l in clean(v) { out.append("@\(k).detail: \(l)") }
                }
            }
            out.append("")
        }
        return out.joined(separator: "\n") + "\n"
    }

    private func clean(_ s: String) -> [String] {
        s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
