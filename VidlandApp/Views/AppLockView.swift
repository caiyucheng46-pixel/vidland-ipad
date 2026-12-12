import SwiftUI

/// 启动解锁页。首次进入自设口令；此后以口令或生物识别解锁。
/// 成功解锁后进入分区选择，之后分区间切换不再校验。
struct AppLockView: View {
    @ObservedObject var lock: AppLock
    @State private var password = ""
    @State private var confirm = ""
    @State private var message = ""

    var body: some View {
        ZStack {
            Color(hex: 0x081626).ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(Color(hex: 0xC9A763))
                    .accessibilityLabel("维兰德政务系统")

                Text("维兰德政务系统")
                    .font(.title2.bold())
                    .foregroundStyle(.primary)

                if lock.needsSetup {
                    setupForm
                } else {
                    unlockForm
                }

                if !message.isEmpty {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color(hex: 0xE08C7A))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(32)
        }
    }

    private var setupForm: some View {
        VStack(spacing: 14) {
            Text("首次使用 · 设置进入口令")
                .font(.headline)
            SecureField("设置口令（至少 6 位）", text: $password)
                .textContentType(.newPassword)
                .autocorpusDisabled()
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
            SecureField("再次输入口令", text: $confirm)
                .textContentType(.newPassword)
                .autocorpusDisabled()
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
            Button {
                guard password == confirm else {
                    message = "两次输入的口令不一致"; return
                }
                if let err = lock.setPassword(password) {
                    message = err
                } else {
                    password = ""; confirm = ""; message = ""
                }
            } label: {
                Text("设置并进入").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(hex: 0xC9A763))
            Text("口令经 PBKDF2-HMAC-SHA256 派生后存于本机钥匙串，不会上传。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var unlockForm: some View {
        VStack(spacing: 14) {
            if lock.lockoutSeconds > 0 {
                Text("尝试次数过多，请在 \(lock.lockoutSeconds) 秒后重试")
                    .font(.caption).foregroundStyle(.red)
            }
            SecureField("输入进入口令", text: $password)
                .textContentType(.password)
                .autocorpusDisabled()
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
            Button {
                if lock.lockoutSeconds > 0 { return }
                if lock.verify(password: password) {
                    password = ""; message = ""
                } else {
                    message = "口令不正确"
                }
            } label: {
                Text("解锁").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(hex: 0xC9A763))

            if lock.biometricAvailable {
                Button {
                    lock.unlockWithBiometrics { ok in
                        if !ok { message = "生物识别未通过，可使用口令" }
                    }
                } label: {
                    Label("使用\(lock.biometricName)解锁",
                          systemImage: lock.biometricName == "面容识别" ? "faceid" : "touchid")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: 0xC9A763))
            }
        }
    }
}

// MARK: - 关闭自动大写与拼写纠正（避免口令被系统学习）
extension View {
    func autocorpusDisabled() -> some View {
        self.autocapitalization(.none)
            .disableAutocorrection(true)
            .textInputAutocapitalization(.never)
    }
}
