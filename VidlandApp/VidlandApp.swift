import SwiftUI

/// 维兰德政务系统 · 单应用。
/// 启动先解锁（口令或生物识别），解锁后进入分区选择；分区间切换不再校验。
@main
struct VidlandApp: App {
    @StateObject private var lock = AppLock.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if lock.isUnlocked {
                    RootView { lock.lock() }
                } else {
                    AppLockView(lock: lock)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                // 体检 App 通过「打开方式」送来 .vdlhealth 体检单包。
                // 先解密校验并加密入库；档案号校验在 Web 层按当前主体复核。
                guard url.isFileURL else { return }
                _ = try? ExamSheetBridge.shared.intake(fileURL: url, currentSubjectRef: nil)
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    LocalServer.shared.start()
                } else if phase == .background {
                    // 进入后台即锁定；释放所有临时明文影像。
                    lock.lock()
                }
            }
        }
    }
}
