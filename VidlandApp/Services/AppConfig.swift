import Foundation
import WebKit

/// 应用级常量。单应用四分区，全部数据在同一沙盒内。
enum AppConfig {
    /// 固定客户端标识。离线本机即授权方，令牌绑定 UA 时申请与访问一致。
    static let userAgent = "VidlandiPad/1.0 (iPadOS; Offline)"

    /// 所有 WKWebView 共享同一进程池，Cookie（含 HttpOnly 令牌）跨终端通用。
    static let processPool = WKProcessPool()

    static func webConfiguration() -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.processPool = processPool
        c.websiteDataStore = .default()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let content = WKUserContentController()
        // 注入原生影像桥：window.vdlNative.call(...) → postMessage → 原生回调。
        let bridge = """
        (function(){
          if (window.__vdlBridgeInstalled) return;
          window.__vdlBridgeInstalled = true;
          var seq = 0, waits = {};
          window.__vdlNativeResolve = function (s) {
            try {
              var r = JSON.parse(s), k = r._token;
              if (k && waits[k]) { var f = waits[k]; delete waits[k]; f(r); }
            } catch (e) {}
          };
          window.vdlNative = {
            call: function (opts) {
              return new Promise(function (resolve) {
                var t = 'n' + (++seq) + '-' + Date.now();
                waits[t] = resolve;
                var m = Object.assign({}, opts, {_token: t});
                try { window.webkit.messageHandlers.vdlNative.postMessage(m); }
                catch (e) { delete waits[t]; resolve({ok:false, error:String(e)}); }
              });
            },
            captureVideo: function (kind, label, note) {
              return this.call({action:'capture', mode:'video',
                                kind:kind||'inspection', label:label||'', note:note||''});
            },
            capturePhoto: function (kind, label, note) {
              return this.call({action:'capture', mode:'photo',
                                kind:kind||'face', label:label||'', note:note||''});
            },
            listExamSheets: function () {
              return this.call({action:'listExamSheets'});
            },
            openFramePair: function (videoId) {
              return this.call({action:'openFramePair', videoId:videoId||''});
            },
            captureFaceFrame: function (sourceId) {
              return this.call({action:'captureFaceFrame', sourceId:sourceId||''});
            },
            pickIdentityFrames: function (videoId) {
              return this.call({action:'pickIdentityFrames', videoId:videoId||''});
            },
            extractIdentityFrame: function (videoId) {
              return this.call({action:'extractIdentityFrame', videoId:videoId||''});
            },
            getAssetDataURL: function (assetId) {
              return this.call({action:'getAssetDataURL', assetId:assetId||''});
            },
            playAsset: function (assetId) {
              return this.call({action:'playAsset', assetId:assetId||''});
            },
            getIdentityFrameDataURL: function (frameId) {
              return this.call({action:'getIdentityFrameDataURL', frameId:frameId||''});
            },
            previewIdentityFrame: function (frameId) {
              return this.call({action:'previewIdentityFrame', frameId:frameId||''});
            },
            inspectRecord: function (kind, label, note, script, prepare) {
              return this.call({action:'inspectRecord', kind:kind||'inspection',
                                label:label||'', note:note||'', script:script||[],
                                prepare:prepare||20});
            },
            list: function (kind) { return this.call({action:'list', kind:kind||''}); },
            say: function (text) { return this.call({action:'say', text:text||''}); },
            saySequence: function (lines) { return this.call({action:'saySequence', lines:lines||[]}); },
            stopVoice: function () { return this.call({action:'stopVoice'}); },
            setVoice: function (on) { return this.call({action:'setVoice', on:!!on}); },
            purgeAll: function () { return this.call({action:'purgeAll'}); }
          };
        })();
        """
        content.addUserScript(WKUserScript(source: bridge,
                                           injectionTime: .atDocumentStart,
                                           forMainFrameOnly: false))
        content.add(MediaCaptureCoordinator.shared, name: "vdlNative")
        c.userContentController = content
        return c
    }

    /// 全清时擦除 WKWebView 持久化数据（Cookie / localStorage / 磁盘缓存）。
    /// 只清 .default() 数据存储，保留进程池本身以免运行中的 WebView 崩溃。
    static func purgeWebViewData(completion: (() -> Void)? = nil) {
        let store = WKWebsiteDataStore.default()
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                         modifiedSince: Date.distantPast) {
            URLCache.shared.removeAllCachedResponses()
            completion?()
        }
    }
}
