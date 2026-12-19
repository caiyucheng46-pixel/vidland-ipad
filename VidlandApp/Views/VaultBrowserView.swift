import SwiftUI
import AVKit
import AVFoundation

/// 影像库浏览 / 审核视图。影像只在内存解密展示，播放使用受保护临时文件，
/// 播放结束立即销毁。不接入系统分享、不写入照片库、不留明文缓存。
struct VaultBrowserView: View {
    @State private var assets: [SecureMediaVault.Asset] = []
    @State private var filter: SecureMediaVault.Kind? = nil
    @State private var selected: SecureMediaVault.Asset?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var loader: SecureAssetLoader?
    @State private var statusObservation: NSKeyValueObservation?
    @State private var message = ""
    @State private var showMessage = false

    private let vault = SecureMediaVault.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x081626).ignoresSafeArea()
                List {
                    Section {
                        Picker("类别", selection: $filter) {
                            Text("全部").tag(nil as SecureMediaVault.Kind?)
                            ForEach(SecureMediaVault.Kind.allCases, id: \.self) { k in
                                Text(k.label).tag(k as SecureMediaVault.Kind?)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    Section {
                        ForEach(filtered) { a in
                            Button { open(a) } label: { assetRow(a) }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { delete(a) } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("影像库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { refresh() } label: {
                        Image(systemName: "arrow.clockwise")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("刷新")
                }
            }
            .sheet(item: $selected) { a in
                detail(a)
            }
            .alert("影像库", isPresented: $showMessage) {
                Button("知道了", role: .cancel) {}
            } message: { Text(message) }
            .onAppear(perform: refresh)
        }
    }

    private var filtered: [SecureMediaVault.Asset] {
        filter == nil ? assets : assets.filter { $0.kind == filter }
    }

    private func refresh() {
        // 身份帧不单独列出：它们归入对应的展示视频，在视频详情里查看/切换。
        let hidden = [IdentityFrameStore.faceName, IdentityFrameStore.bodyName,
                      IdentityFrameStore.legacyName]
        assets = vault.list()
            .filter { !( $0.kind == .natIdentity && hidden.contains($0.label) ) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var isImageAsset: Bool {
        guard let a = selected else { return false }
        return a.ext == "jpg" || a.ext == "png"
    }

    private func open(_ a: SecureMediaVault.Asset) { selected = a }

    private func time(_ t: Double) -> String {
        let d = Date(timeIntervalSince1970: t)
        let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm"
        return f.string(from: d)
    }

    @ViewBuilder
    private func assetRow(_ a: SecureMediaVault.Asset) -> some View {
        HStack(spacing: 14) {
            Image(systemName: (a.ext == "jpg" || a.ext == "png") ? "photo" : "video")
                .font(.title3)
                .foregroundStyle(Color(hex: 0xC9A763))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(a.label).font(.headline)
                Text(metaText(a))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !a.note.isEmpty {
                    Text(a.note).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .frame(minHeight: 56)
    }

    private func metaText(_ a: SecureMediaVault.Asset) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(a.byteCount),
                                             countStyle: .file)
        return "\(a.kind.label) · \(size) · \(time(a.createdAt))"
    }

    @ViewBuilder
    private func detail(_ a: SecureMediaVault.Asset) -> some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if isImageAsset {
                    if let img = image {
                        Image(uiImage: img).resizable().scaledToFit()
                    } else {
                        ProgressView().tint(.white)
                    }
                } else if let p = player {
                    VideoPlayer(player: p)
                        .ignoresSafeArea()
                } else {
                    ProgressView().tint(.white)
                }
            }
            .navigationTitle(a.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if a.kind == .identityDisplay {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if let p = player { p.pause() }
                            showFramePair(a.id)
                        } label: {
                            Label("身份帧", systemImage: "person.crop.square")
                        }
                        .accessibilityLabel("查看该视频的正脸帧与全身帧")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { closeDetail() }
                }
            }
            .onAppear { loadDetail(a) }
            .onDisappear { closeDetail() }
        }
    }

    private func loadDetail(_ a: SecureMediaVault.Asset) {
        if isImageAsset {
            switch vault.openImage(a.id) {
            case .success(let data): image = UIImage(data: data)
            case .failure(let e): notify(e.localizedDescription)
            }
        } else {
            let l = SecureAssetLoader(assetId: a.id)
            loader = l
            let p = l.makePlayer()
            player = p
            // 监听解码/加载失败：AVAssetResourceLoader 出错时不要停在无限转圈。
            statusObservation = p.currentItem?.observe(\.status, options: [.initial, .new]) { item, _ in
                if item.status == .failed {
                    let d = item.error?.localizedDescription ?? "未知解码错误"
                    DispatchQueue.main.async { self.notify("播放失败：\(d)") }
                }
            }
        }
    }

    private func closeDetail() {
        player?.pause()
        statusObservation?.invalidate()
        statusObservation = nil
        player = nil
        loader = nil
        image = nil
        selected = nil
    }

    private func delete(_ a: SecureMediaVault.Asset) {
        vault.remove(a.id)
        refresh()
    }

    /// 打开与该视频关联的正脸帧/全身帧查看器。
    private func showFramePair(_ videoId: String) {
        guard let win = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow }),
              var root = win.rootViewController else { return }
        while let presented = root.presentedViewController { root = presented }
        let vc = FramePairViewer(videoId: videoId)
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .formSheet
        nav.navigationBar.tintColor = UIColor(hex: 0xC9A763)
        root.present(nav, animated: true)
    }

    private func notify(_ s: String) { message = s; showMessage = true }
}
