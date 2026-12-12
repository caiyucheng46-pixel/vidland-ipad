import Foundation

/// 本机登记册引擎。完全替代服务端的 store.json + /api/store 接口。
///
/// 存档是 `{rev, data{key:value}}`：data 的每个键独立，客户端以 key 级
/// delta（{vdl:1, baseRev, set, del}）提交，本引擎按键合并。版本号单调
/// 递增，通过 X-Rev 响应头回给 WKWebView 里的 vidland-store.js。
///
/// 线程安全：所有访问都在一把递归锁内；落盘用原子写（先写临时文件再
/// 替换），避免 App 被系统挂起时留下半截 JSON。
final class OfflineStore {

    static let shared = OfflineStore()

    struct Snapshot {
        var rev: Int = 0
        var data: [String: String] = [:]
    }

    private var state = Snapshot()
    private let lock = NSRecursiveLock()
    private let fileURL: URL
    private let fm = FileManager.default

    /// 离线容器放在 Application Support，不受 iCloud 备份干扰之外的额外约束；
    /// 两个 App 通过 App Group 共享同一目录（若配置了 group 容器）。
    init(containerURL: URL? = nil) {
        let base = containerURL ?? OfflineStore.defaultContainer()
        try? fm.createDirectory(at: base, withIntermediateDirectories: true, attributes: nil)
        self.fileURL = base.appendingPathComponent("store.json")
        load()
    }

    static func defaultContainer() -> URL {
        let fm = FileManager.default
        // 单应用四分区：全部数据在同一应用沙盒内，不使用 App Group。
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vidland", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }

    // MARK: - 读取

    func all() -> [String: String] {
        lock.lock(); defer { lock.unlock() }
        return state.data
    }

    func get(_ key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return state.data[key]
    }

    var rev: Int {
        lock.lock(); defer { lock.unlock() }
        return state.rev
    }

    var revString: String { String(rev) }

    /// 若磁盘上存在旧的桌面版存档（结构相同），可用 importStore(json:) 导入。
    func load() {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { state = Snapshot(); return }
        var snap = Snapshot()
        snap.rev = (obj["rev"] as? Int) ?? 0
        if let d = obj["data"] as? [String: Any] {
            for (k, v) in d {
                if let s = v as? String { snap.data[k] = s }
                else { snap.data[k] = (try? JSONSerialization.data(withJSONObject: v)) .flatMap { String(data: $0, encoding: .utf8) } ?? "" }
            }
        }
        state = snap
    }

    // MARK: - 合并写入

    /// 应用一个 key 级 delta。返回 false 表示 baseRev 落后（调用方回 409）。
    @discardableResult
    func apply(set: [String: String], del: [String], baseRev: Int?, guarded: Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if guarded, let base = baseRev, base < state.rev { return false }
        for k in del { state.data.removeValue(forKey: k) }
        for (k, v) in set { state.data[k] = v }
        state.rev += 1
        persistLocked()
        return true
    }

    func removeAll() {
        lock.lock(); defer { lock.unlock() }
        state = Snapshot(rev: state.rev + 1, data: [:])
        persistLocked()
    }

    /// 从桌面版 store.json 导入（整包替换）。用于把现有登记册搬进 iPad。
    func importStore(_ json: Data) throws {
        guard let obj = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              let d = obj["data"] as? [String: Any] else {
            throw NSError(domain: "VidlandStore", code: 1, userInfo: nil)
        }
        lock.lock(); defer { lock.unlock() }
        var snap = Snapshot()
        snap.rev = (obj["rev"] as? Int) ?? 0
        for (k, v) in d { if let s = v as? String { snap.data[k] = s } }
        state = snap
        persistLocked()
    }

    /// 导出为桌面同构 store.json。
    func exportStore() throws -> Data {
        lock.lock(); defer { lock.unlock() }
        return try JSONSerialization.data(withJSONObject: [
            "rev": state.rev,
            "data": state.data
        ], options: [.prettyPrinted, .sortedKeys])
    }

    private func persistLocked() {
        var snap = state
        let obj: [String: Any] = ["rev": snap.rev, "data": snap.data]
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return }
        let tmp = fileURL.deletingLastPathComponent()
            .appendingPathComponent("store.json.\(UUID().uuidString).tmp")
        try? data.write(to: tmp, options: .atomic)
        try? fm.replaceItemAt(fileURL, withItemAt: tmp)
        if fm.fileExists(atPath: tmp.path) { try? fm.removeItem(at: tmp) }
    }
}
