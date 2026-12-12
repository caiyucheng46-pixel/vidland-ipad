import Foundation
import Security
import LocalAuthentication
import CommonCrypto
import SwiftUI

/// 应用锁。首次进入自设密码，此后启动时以密码或生物识别解锁。
/// 解锁一次后，内部各分区（公民 / 管理 / 归化 / 影像库）之间切换不再校验。
///
/// 口令只以 PBKDF2-HMAC-SHA256（NIST SP 800-132）派生值存 Keychain，
/// 随机 salt，永不存明文。生物识别由 LocalAuthentication 处理，
/// 系统不向本应用返回指纹/面容数据。
final class AppLock: ObservableObject {

    static let shared = AppLock()

    @Published var isUnlocked = false
    @Published var needsSetup = false
    @Published var biometricAvailable = false
    @Published var biometricName = "生物识别"

    private let service = "com.vidland.applock.v1"
    private let account = "credential"
    private let failService = "com.vidland.applock.fails"
    private let failAccount = "state"
    private let iterations: UInt32 = 180_000
    private let maxFailures = 5
    private let baseLockSeconds: TimeInterval = 30

    /// 距离可再次尝试的秒数；0 表示可尝试。
    @Published private(set) var lockoutSeconds = 0
    private var countdown: Timer?

    private init() {
        needsSetup = !hasCredential()
        refreshBiometric()
        refreshLockout()
    }

    // MARK: - 状态

    private func hasCredential() -> Bool {
        let q: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess
    }

    func refreshBiometric() {
        let ctx = LAContext()
        var error: NSError?
        let ok = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                       error: &error)
        biometricAvailable = ok
        if ok {
            switch ctx.biometryType {
            case .faceID:  biometricName = "面容识别"
            case .touchID: biometricName = "指纹识别"
            default:       biometricName = "生物识别"
            }
        }
    }

    // MARK: - 设置口令（首次）

    /// 设置结果：nil 表示成功，否则为错误描述。
    @discardableResult
    func setPassword(_ password: String) -> String? {
        guard password.count >= 6 else { return "口令至少 6 位" }
        var salt = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &salt) == errSecSuccess else {
            return "无法生成随机种子"
        }
        let derived = derive(password, salt: Data(salt), iterations: iterations)
        // 存储格式：salt(32) || derived(32)
        var blob = Data(salt)
        blob.append(derived)
        let del: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        SecItemDelete(del as CFDictionary)
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: blob,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { return "口令保存失败" }
        needsSetup = false
        isUnlocked = true
        return nil
    }

    // MARK: - 解锁

    func verify(password: String) -> Bool {
        let q: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let blob = item as? Data, blob.count == 64 else { return false }
        let salt = blob.subdata(in: 0..<32)
        let stored = blob.subdata(in: 32..<64)
        if lockoutSeconds > 0 { return false }
        let candidate = derive(password, salt: salt, iterations: iterations)
        let ok = candidate.elementsEqual(stored)
        if ok {
            clearFailures()
            isUnlocked = true
        } else {
            registerFailure()
        }
        return ok
    }

    // MARK: - 在线暴力破解防护（E1）

    private struct FailState: Codable {
        var count: Int
        var firstAt: TimeInterval
        var until: TimeInterval
    }

    private func registerFailure() {
        var st = readFailState() ?? FailState(count: 0, firstAt: Date().timeIntervalSince1970, until: 0)
        st.count += 1
        if st.count >= maxFailures {
            let multiplier = pow(2.0, Double(min(st.count - maxFailures, 8)))
            st.until = Date().timeIntervalSince1970 + baseLockSeconds * multiplier
        }
        writeFailState(st)
        applyLockout(st)
    }

    private func clearFailures() {
        let del: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: failService,
            kSecAttrAccount: failAccount
        ]
        SecItemDelete(del as CFDictionary)
        lockoutSeconds = 0
        countdown?.invalidate(); countdown = nil
    }

    private func readFailState() -> FailState? {
        let q: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: failService,
            kSecAttrAccount: failAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(FailState.self, from: data)
    }

    private func writeFailState(_ st: FailState) {
        guard let data = try? JSONEncoder().encode(st) else { return }
        let del: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: failService,
            kSecAttrAccount: failAccount
        ]
        SecItemDelete(del as CFDictionary)
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: failService,
            kSecAttrAccount: failAccount,
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        SecItemAdd(add as CFDictionary, nil)
    }

    private func applyLockout(_ st: FailState) {
        let remain = Int(ceil(st.until - Date().timeIntervalSince1970))
        guard remain > 0 else { lockoutSeconds = 0; return }
        lockoutSeconds = remain
        countdown?.invalidate()
        countdown = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            self.lockoutSeconds -= 1
            if self.lockoutSeconds <= 0 { self.lockoutSeconds = 0; t.invalidate() }
        }
    }

    func refreshLockout() {
        if let st = readFailState() { applyLockout(st) }
    }

    /// 生物识别解锁。completion 在主线程返回是否成功。
    func unlockWithBiometrics(completion: @escaping (Bool) -> Void) {
        let ctx = LAContext()
        ctx.localizedReason = "验证身份以进入维兰德政务系统"
        ctx.localizedFallbackTitle = "改用口令"
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                    error: &error) else {
            completion(false); return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                           localizedReason: "验证身份以进入维兰德政务系统") { ok, _ in
            DispatchQueue.main.async {
                if ok { self.isUnlocked = true }
                completion(ok)
            }
        }
    }

    func lock() { isUnlocked = false }

    /// 销毁口令（重置）。影像库密文不受影响，但主密钥仍在 Keychain。
    func resetCredential() {
        let del: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        SecItemDelete(del as CFDictionary)
        needsSetup = true
        isUnlocked = false
    }

    // MARK: - PBKDF2

    private func derive(_ password: String, salt: Data, iterations: UInt32) -> Data {
        var out = [UInt8](repeating: 0, count: 32)
        let status = password.withCString { pw -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                pw, strlen(pw),
                [UInt8](salt), salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                iterations, &out, 32)
        }
        return status == kCCSuccess ? Data(out) : Data()
    }
}
