import Foundation
import Network

/// 本机 HTTP 服务。只监听 127.0.0.1，供 WKWebView 以 http 安全上下文加载
/// 页面（crypto.subtle 在 127.0.0.1 可用），并把所有 /api/* 请求路由到离线
/// 引擎。不开放任何局域网端口，设备飞行模式下同样工作。
final class LocalServer {

    static let shared = LocalServer()

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "vidland.local.server", qos: .userInitiated)
    private let store = OfflineStore.shared
    private let vault = OfflineVault.shared
    private let protocols = OfflineProtocols.shared

    /// 单应用固定端口，所有分区共用。
    private init() {}

    func start() {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("127.0.0.1"),
            port: NWEndpoint.Port(integerLiteral: UInt16(AppConfigPort.local)))
        listener = try? NWListener(using: params)
        listener?.newConnectionHandler = { [weak self] conn in
            self?.handle(conn)
        }
        listener?.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - 连接处理

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTP(on: connection, buffer: Data())
    }

    private func receiveHTTP(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            var buf = buffer
            if let d = data { buf.append(d) }
            if let sep = buf.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buf[buf.startIndex..<sep.lowerBound]
                let bodyStart = sep.upperBound
                let header = String(data: headerData, encoding: .utf8) ?? ""
                let lines = header.split(separator: "\r\n")
                let requestLine = lines.first.map(String.init) ?? ""
                let parts = requestLine.split(separator: " ")
                let method = parts.first.map(String.init) ?? "GET"
                let target = parts.count > 1 ? String(parts[1]) : "/"
                var contentLength = 0
                for l in lines.dropFirst() {
                    if l.lowercased().hasPrefix("content-length:") {
                        contentLength = Int(l.split(separator: ":").last?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0
                    }
                }
                let total = bodyStart.advanced(by: contentLength)
                if buf.count >= total {
                    let body = buf[bodyStart..<total]
                    let remaining = buf[total...]
                    let response = self.route(method: method, path: target, body: Data(body))
                    self.send(response, on: conn) {
                        if !remaining.isEmpty {
                            self.receiveHTTP(on: conn, buffer: Data(remaining))
                        } else if !isComplete {
                            self.receiveHTTP(on: conn, buffer: Data())
                        } else {
                            conn.cancel()
                        }
                    }
                    return
                }
            }
            if isComplete || error != nil { conn.cancel(); return }
            self.receiveHTTP(on: conn, buffer: buf)
        }
    }

    private func send(_ data: Data, on conn: NWConnection, done: @escaping () -> Void) {
        conn.send(content: data, completion: .contentProcessed { _ in done() })
    }

    // MARK: - 路由

    private struct Resp {
        var status: Int = 200
        var headers: [String: String] = [:]
        var body: Data = Data()
    }

    private func route(method: String, path raw: String, body: Data) -> Data {
        let pathOnly = raw.split(separator: "?").first.map(String.init) ?? raw
        let resp: Resp
        switch (method, pathOnly) {

        // ---- 登记册 ----
        case ("GET", "/api/store"):
            var r = json(store.all())
            r.headers["X-Rev"] = store.revString
            resp = r

        case ("PUT", "/api/store"):
            resp = handleStoreWrite(body)

        case ("GET", "/api/store/rev"):
            var r = Resp()
            r.body = Data(store.revString.utf8)
            r.headers["Content-Type"] = "text/plain; charset=utf-8"
            r.headers["X-Rev"] = store.revString
            resp = r

        case ("POST", "/api/store/reset"):
            store.removeAll()
            var r = ok(["ok": true])
            r.headers["X-Rev"] = store.revString
            resp = r

        // ---- 密库 ----
        case ("GET", "/api/vault/seed"):
            resp = ok(["ok": true, "seed": vault.broadcastSeed()])

        case ("POST", "/api/vault/open"):
            resp = handleVaultOpen(body)

        // ---- 规程 ----
        case ("GET", "/api/protocols"):
            resp = ok(protocols.drafts())

        case ("PUT", "/api/protocols"):
            resp = handleProtocolWrite(body)

        // ---- 访问审计（离线本机即授权方，直接放行） ----
        case ("POST", "/api/audit/enter"):
            resp = ok(["state": "LOCAL", "local": true])

        case ("GET", "/api/audit/status"):
            resp = ok(["state": "GRANTED", "local": true])

        case ("GET", "/api/audit/ping"):
            resp = ok([
                "ok": true,
                "peer": "127.0.0.1",
                "host": "127.0.0.1:\(AppConfigPort.local)",
                "origin": "http://127.0.0.1:\(AppConfigPort.local)",
                "site": "same-origin",
                "session": true,
                "keyMode": "LOCAL",
                "auth": "本机运行"
            ])

        case ("GET", "/api/audit/data"):
            resp = ok(auditData())

        case ("POST", "/api/audit/purge"):
            resp = ok(["ok": true])

        case ("POST", "/api/audit/policy"),
             ("POST", "/api/audit/approve"),
             ("POST", "/api/audit/deny"),
             ("POST", "/api/audit/revoke"),
             ("POST", "/api/audit/device"):
            resp = ok(["ok": true, "rev": 1])

        // ---- 静态资源 ----
        default:
            resp = serveStatic(pathOnly, method: method)
        }

        return serialise(resp)
    }

    private func handleStoreWrite(_ body: Data) -> Resp {
        guard let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let setAny = obj["set"] as? [String: Any],
              let del = obj["del"] as? [String] else {
            return fail(400, "BAD_DELTA")
        }
        var set: [String: String] = [:]
        for (k, v) in setAny { set[k] = v as? String ?? "" }
        let base = obj["baseRev"] as? Int
        let guarded = (obj["guard"] as? Bool) ?? false
        let applied = store.apply(set: set, del: del, baseRev: base, guarded: guarded)
        if !applied {
            var r = fail(409, "REV_CONFLICT")
            r.headers["X-Rev"] = store.revString
            return r
        }
        var r = ok(["ok": true])
        r.headers["X-Rev"] = store.revString
        return r
    }

    private func handleVaultOpen(_ body: Data) -> Resp {
        guard let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let env = obj["envelope"] as? [String: Any] else {
            return fail(400, "BAD_ENVELOPE")
        }
        switch vault.open(envelope: env) {
        case .success(let plain):
            return ok(["ok": true, "plain": plain])
        case .failure(let err):
            return fail(400, "OPEN_DENIED", message: String(describing: err))
        }
    }

    private func handleProtocolWrite(_ body: Data) -> Resp {
        guard let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return fail(400, "BAD_BODY")
        }
        // 管理端写回：levels 里每个等级的步骤数组。
        if let levels = obj["levels"] as? [String: [[String: Any]]] {
            for (lv, steps) in levels { protocols.write(level: lv, steps: steps) }
        }
        return ok(protocols.drafts())
    }

    private func auditData() -> [String: Any] {
        // 离线环境没有远程设备申请；台账只保留本机访问记录。
        return [
            "requests": [],
            "tokens": [],
            "devices": [],
            "policy": [
                "validHours": 24,
                "sessionMinutes": 0,
                "terminals": ["*"],
                "once": false
            ],
            "rev": 1,
            "logs": [],
            "keyMode": "LOCAL"
        ]
    }

    // MARK: - 静态资源

    private func serveStatic(_ path: String, method: String) -> Resp {
        guard method == "GET" || method == "HEAD" else { return fail(405, "METHOD") }
        var rel = path == "/" ? "/index.html" : path
        rel = rel.replacingOccurrences(of: "/..", with: "")
        let name = String(rel.dropFirst())
        guard let dir = Bundle.main.url(forResource: "Web", withExtension: nil) else {
            return fail(404, "NOT_FOUND")
        }
        let file = dir.appendingPathComponent(name)
        var isFile: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isFile),
              !isFile.boolValue,
              let data = try? Data(contentsOf: file) else {
            return fail(404, "NOT_FOUND")
        }
        var r = Resp(status: 200, body: method == "HEAD" ? Data() : data)
        r.headers["Content-Type"] = mime(name)
        // 静态资源来自 App bundle：版本随 IPA 更新，必须禁止 WebView 复用旧副本。
        r.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, max-age=0"
        r.headers["Pragma"] = "no-cache"
        r.headers["Expires"] = "0"
        return r
    }

    private func mime(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "html": return "text/html; charset=utf-8"
        case "js":   return "application/javascript; charset=utf-8"
        case "css":  return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png":  return "image/png"
        case "svg":  return "image/svg+xml"
        case "ico":  return "image/x-icon"
        default:     return "application/octet-stream"
        }
    }

    // MARK: - 响应构造

    private func ok(_ obj: [String: Any]) -> Resp {
        var r = Resp()
        r.body = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
        r.headers["Content-Type"] = "application/json; charset=utf-8"
        return r
    }

    private func json(_ dict: [String: String]) -> Resp {
        var r = Resp()
        r.body = (try? JSONSerialization.data(withJSONObject: dict)) ?? Data()
        r.headers["Content-Type"] = "application/json; charset=utf-8"
        return r
    }

    private func fail(_ status: Int, _ code: String, message: String? = nil) -> Resp {
        var obj: [String: Any] = ["ok": false, "error": code]
        if let m = message { obj["message"] = m }
        var r = Resp(status: status)
        r.body = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
        r.headers["Content-Type"] = "application/json; charset=utf-8"
        return r
    }

    private func serialise(_ r: Resp) -> Data {
        let reason: String
        switch r.status {
        case 200: reason = "OK"
        case 400: reason = "Bad Request"
        case 404: reason = "Not Found"
        case 405: reason = "Method Not Allowed"
        case 409: reason = "Conflict"
        default:  reason = "Error"
        }
        var head = "HTTP/1.1 \(r.status) \(reason)\r\n"
        head += "Content-Length: \(r.body.count)\r\n"
        head += "Connection: keep-alive\r\n"
        head += "X-VDL-Mode: offline\r\n"
        for (k, v) in r.headers { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        var out = Data(head.utf8)
        out.append(r.body)
        return out
    }
}
