import SwiftUI
import WebKit

/// 承载单个政务终端的原生视图。
struct TerminalWebView: UIViewRepresentable {

    let terminal: Terminal
    @Binding var isLoading: Bool
    @Binding var loadError: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero, configuration: AppConfig.webConfiguration())
        web.customUserAgent = AppConfig.userAgent
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.scrollView.contentInsetAdjustmentBehavior = .automatic
        web.scrollView.keyboardDismissMode = .onDrag
        web.backgroundColor = UIColor(hex: 0x081626)
        context.coordinator.webView = web
        context.coordinator.attachObservers()
        load(web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let expected = url.absoluteString
        if web.url?.absoluteString != expected { load(web) }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.detachObservers()
    }

    private var url: URL {
        var c = URLComponents(string: "http://127.0.0.1:\(AppConfigPort.local)\(terminal.path)")!
        c.queryItems = [URLQueryItem(name: "app", value: "ipad")]
        return c.url!
    }

    private func load(_ web: WKWebView) {
        isLoading = true
        loadError = nil
        // 必须忽略本地缓存：覆盖安装后 App 沙盒里的 WKWebView diskCache 仍保留旧 JS/HTML，
        // 默认缓存策略会让用户看到上一版界面，误以为改动没生效。
        web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                            timeoutInterval: 15))
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        let parent: TerminalWebView
        private var nativeObserver: NSObjectProtocol?
        private var reloadObserver: NSObjectProtocol?

        init(_ parent: TerminalWebView) { self.parent = parent }

        func attachObservers() {
            nativeObserver = NotificationCenter.default.addObserver(
                forName: .vdlNativeResult, object: nil, queue: .main
            ) { [weak self] note in
                guard let self = self,
                      let json = note.userInfo?["json"] as? String else { return }
                let escaped = json.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "'", with: "\\'")
                self.webView?.evaluateJavaScript(
                    "window.__vdlNativeResolve && window.__vdlNativeResolve('\(escaped)');",
                    completionHandler: nil)
            }
            reloadObserver = NotificationCenter.default.addObserver(
                forName: .vdlReloadTerminal, object: nil, queue: .main
            ) { [weak self] note in
                guard let self = self, note.object as? String == parent.terminal.id else { return }
                self.webView?.reloadFromOrigin()
            }
        }

        func detachObservers() {
            if let o = nativeObserver { NotificationCenter.default.removeObserver(o) }
            if let o = reloadObserver { NotificationCenter.default.removeObserver(o) }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.isLoading = false
            if let vc = webView.viewController {
                MediaCaptureCoordinator.shared.attach(presenter: vc)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
            parent.loadError = error.localizedDescription
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            parent.isLoading = false
            parent.loadError = error.localizedDescription
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping () -> Void) {
            guard let vc = webView.viewController else { completionHandler(); return }
            let ac = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            ac.addAction(UIAlertAction(title: "知道了", style: .default) { _ in completionHandler() })
            vc.present(ac, animated: true)
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (Bool) -> Void) {
            guard let vc = webView.viewController else { completionHandler(false); return }
            let ac = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            ac.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            ac.addAction(UIAlertAction(title: "确认", style: .default) { _ in completionHandler(true) })
            vc.present(ac, animated: true)
        }
    }
}

extension UIView {
    var viewController: UIViewController? {
        var responder: UIResponder? = self
        while let r = responder {
            if let vc = r as? UIViewController { return vc }
            responder = r.next
        }
        return nil
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension WKWebView {
    func reloadFromOrigin() {
        guard let url = url else { return }
        load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                        timeoutInterval: 15))
    }
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

extension Notification.Name {
    static let vdlReloadTerminal = Notification.Name("vdl.reload.terminal")
}
