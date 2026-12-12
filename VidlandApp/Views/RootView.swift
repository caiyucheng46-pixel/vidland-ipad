import SwiftUI
import UniformTypeIdentifiers

/// 解锁后的入口：选择分区。分区之间切换不再校验口令或生物识别。
struct RootView: View {
    @State private var zone: Zone? = nil
    @State private var showImport = false
    @State private var shareItem: ShareItem?
    @State private var notice = ""
    @State private var showNotice = false
    private let store = OfflineStore.shared
    let onLock: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x081626).ignoresSafeArea()
                if let z = zone {
                    ZoneWorkspace(zone: z, onExit: { zone = nil })
                } else {
                    zonePicker
                }
            }
        }
        .sheet(isPresented: $showImport) {
            DocumentPicker { result in
                switch result {
                case .success(let url):
                    do {
                        let data = try Data(contentsOf: url)
                        try store.importStore(data)
                        notice = "登记册已导入，安检与所有分区现已使用这份数据。"
                    } catch {
                        notice = "导入失败：\(error.localizedDescription)"
                    }
                    showImport = false; showNotice = true
                case .failure:
                    showImport = false
                }
            }
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .alert("登记册", isPresented: $showNotice) {
            Button("知道了", role: .cancel) {}
        } message: { Text(notice) }
        .onAppear { LocalServer.shared.start() }
    }

    private var zonePicker: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "building.columns")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(Color(hex: 0xC9A763))
                    .padding(.top, 30)
                Text("维兰德政务系统")
                    .font(.title.bold())
                Text("选择工作分区")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 18),
                                    GridItem(.flexible(), spacing: 18)], spacing: 18) {
                    ForEach(Zone.allCases) { z in
                        Button { zone = z } label: { zoneCard(z) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(z.title)：\(z.subtitle)")
                    }
                }
                .padding(.horizontal, 4)

                HStack(spacing: 12) {
                    Button { showImport = true } label: {
                        Label("导入登记册", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color(hex: 0xC9A763))
                    .accessibilityLabel("导入桌面版登记册")

                    Button {
                        if let url = try? exportRegister() { shareItem = ShareItem(url: url) }
                    } label: {
                        Label("导出登记册", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color(hex: 0xC9A763))
                    .accessibilityLabel("导出登记册备份")
                }
                .padding(.top, 12)

                Button(role: .destructive) { onLock() } label: {
                    Label("锁定应用", systemImage: "lock")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: 0xC9A763))
                .padding(.top, 8)
            }
            .padding(24)
        }
        .navigationTitle("分区")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func exportRegister() throws -> URL {
        let data = try store.exportStore()
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmm"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("维兰德登记册-\(f.string(from: Date())).vdlstore")
        try data.write(to: url, options: .atomic)
        return url
    }

    private func zoneCard(_ z: Zone) -> some View {
        VStack(spacing: 12) {
            Image(systemName: z.symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(z.tint)
            Text(z.title).font(.headline).foregroundStyle(.primary)
            Text(z.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 150)
        .padding(16)
        .background(Color(hex: 0x0F2337), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(z.tint.opacity(0.35), lineWidth: 1)
        )
    }
}

/// 单个分区内部：TabBar 承载终端，或原生影像库。
/// 支持沉浸式全屏：Web 页面铺满安全区域，导航栏/TabBar 隐藏，
/// 仅保留一枚极小的悬浮退出按钮，不遮挡页面内容。
struct ZoneWorkspace: View {
    let zone: Zone
    let onExit: () -> Void
    @State private var selection: Terminal
    @State private var loading: [String: Bool] = [:]
    @State private var errors: [String: String] = [:]
    @State private var immersive = false

    init(zone: Zone, onExit: @escaping () -> Void) {
        self.zone = zone
        self.onExit = onExit
        self._selection = State(initialValue: zone.terminals.first ?? .portal)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if zone == .vault {
                    VaultBrowserView()
                } else if !zone.terminals.isEmpty {
                    if immersive {
                        // 全屏：直接只渲染当前终端，TabBar 与导航栏都不存在。
                        terminalContent(selection)
                    } else {
                        TabView(selection: $selection) {
                            ForEach(zone.terminals) { t in
                                NavigationStack { terminalContent(t) }
                                    .tag(t)
                                    .tabItem { Label(t.title, systemImage: t.symbol) }
                            }
                        }
                        .tint(zone.tint)
                    }
                }
            }
            .navigationTitle(zone.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(immersive ? .hidden : .automatic, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { onExit() } label: {
                        Image(systemName: "chevron.left")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("返回分区选择")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if zone != .vault {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { immersive = true } } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("全屏显示")
                    }
                }
            }

            if immersive {
                Button { withAnimation(.easeInOut(duration: 0.2)) { immersive = false } } label: {
                    Image(systemName: "rectangle.and.arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.28), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .padding(.top, 10)
                .accessibilityLabel("退出全屏")
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func terminalContent(_ t: Terminal) -> some View {
        ZStack {
            Color(hex: 0x081626).ignoresSafeArea()
            TerminalWebView(
                terminal: t,
                isLoading: loadingBinding(t),
                loadError: errorBinding(t)
            )
            .ignoresSafeArea()
            if loading[t.id] == true {
                ProgressView().progressViewStyle(.circular)
                    .tint(Color(hex: 0xC9A763)).scaleEffect(1.2)
                    .accessibilityLabel("正在载入\(t.title)")
            }
            if let err = errors[t.id] {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 36)).foregroundStyle(Color(hex: 0xC9A763))
                    Text("无法载入\(t.title)").font(.headline)
                    Text(err).font(.caption).foregroundStyle(.secondary)
                    Button("重新载入") {
                        errors[t.id] = nil; loading[t.id] = true
                        NotificationCenter.default.post(name: .vdlReloadTerminal, object: t.id)
                    }
                    .buttonStyle(.borderedProminent).tint(Color(hex: 0xC9A763))
                    .frame(minHeight: 44)
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .navigationTitle(t.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func loadingBinding(_ t: Terminal) -> Binding<Bool> {
        Binding(get: { self.loading[t.id] ?? false }, set: { self.loading[t.id] = $0 })
    }
    private func errorBinding(_ t: Terminal) -> Binding<String?> {
        Binding(get: { self.errors[t.id] }, set: { self.errors[t.id] = $0 })
    }
}


// MARK: - 系统文件选择与分享

struct DocumentPicker: UIViewControllerRepresentable {
    let onResult: (Result<URL, Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
        vc.delegate = context.coordinator
        vc.allowsMultipleSelection = false
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPicker
        init(_ parent: DocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onResult(.success(url)) }
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onResult(.failure(NSError(domain: "cancel", code: -1)))
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
