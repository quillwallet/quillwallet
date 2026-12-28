import SwiftUI
import LocalAuthentication

struct UnlockWalletView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var keystore = KeystoreManager.shared
    
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var isProcessing: Bool = false
    @State private var errorMessage: String?
    
    // 判断当前是“首次创建信封”还是“输入密码解锁”
    private var isCreatingNewVault: Bool {
        !keystore.hasInitializedVault
    }
    
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            
            // 1. 顶部品牌安全图标与标题
            VStack(spacing: 8) {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: isCreatingNewVault ? "shield.checkerboard" : "lock.shield.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.accentColor)
                    )
                
                Text(isCreatingNewVault ? i18n.lockCreateWallet : i18n.appName)
                    .font(.title3)
                    .fontWeight(.bold)
                
                Text(isCreatingNewVault
                     ? i18n.lockCreateHint
                     : i18n.lockOpenHint)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            }
            
            // 2. 密码输入表单区
            VStack(spacing: 10) {
                SecureField(isCreatingNewVault ? i18n.lockInputPassword : i18n.lockNewPassword, text: $password)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 230)
                    .disabled(isProcessing)
                    .onSubmit {
                        if !isCreatingNewVault { handleAction() }
                    }
                
                if isCreatingNewVault {
                    SecureField(i18n.lockConfirmPassword, text: $confirmPassword)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 230)
                        .disabled(isProcessing)
                        .onSubmit { handleAction() }
                }
                
                if let err = errorMessage {
                    Text(err)
                        .font(.caption2)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .frame(width: 230)
                }
            }
            
            // 3. 主操作按钮（创建或解锁）
            VStack(spacing: 10) {
                Button(action: handleAction) {
                    if isProcessing {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(isCreatingNewVault ? i18n.lockCreating : i18n.lockUnlocking)
                        }
                        .frame(width: 230)
                    } else {
                        Text(isCreatingNewVault ? i18n.lockCreateConfirm : i18n.lockUnlockConfirm)
                            .fontWeight(.semibold)
                            .frame(width: 230)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isProcessing || password.isEmpty || (isCreatingNewVault && confirmPassword.isEmpty))
                
                // 仅在已初始化且系统已保存指纹密码时，显示 Touch ID 快捷入口
                if !isCreatingNewVault && hasSavedBiometricPassword {
                    Button(action: unlockWithTouchID) {
                        Label(i18n.lockUseTouchId, systemImage: "touchid")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .disabled(isProcessing)
                }
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - 核心创建与解锁逻辑

    private func handleAction() {
        errorMessage = nil

        if isCreatingNewVault {
            guard password.count >= 6 else {
                errorMessage = i18n.lockWeakPasswordWarn
                return
            }
            guard password == confirmPassword else {
                errorMessage = i18n.lockPasswordMatchWarn
                return
            }
        }

        isProcessing = true
        let inputPass = password

        Task {
            defer {
                DispatchQueue.main.async { self.isProcessing = false }
            }

            do {
                if isCreatingNewVault {
                    try await keystore.createEnvelope(password: inputPass)
                } else {
                    try await keystore.unlockEnvelope(password: inputPass)
                }

                // 顺便将密码存入受 Touch ID 保护的钥匙串，方便下次按指纹秒开
                savePasswordForTouchID(inputPass)

                await MainActor.run {
                    self.password = ""
                    self.confirmPassword = ""
                    // 通知 server 切换为已解锁状态并启动自动锁定计时器
                    self.server.isUnlocked = true
                    self.server.resetAutoLockTimer()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Touch ID 生物识别辅助（仅存储解锁密码，不存任何钱包私钥）

    private var hasSavedBiometricPassword: Bool {
        UserDefaults.standard.bool(forKey: "quill_biometric_enabled")
    }

    private func savePasswordForTouchID(_ pass: String) {
        guard let data = pass.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.quillwallet.biometric.pass",
            kSecAttrAccount as String: "vault_unlock_pass"
        ]
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        if SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess {
            UserDefaults.standard.set(true, forKey: "quill_biometric_enabled")
        }
    }

    private func unlockWithTouchID() {
        let context = LAContext()
        var authError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) else {
            errorMessage = i18n.lockTouchIdDisabled
            return
        }

        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "验证指纹以解封 Quill Wallet") { success, _ in
            guard success else { return }
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.quillwallet.biometric.pass",
                kSecAttrAccount as String: "vault_unlock_pass",
                kSecReturnData as String: true
            ]
            var item: CFTypeRef?
            if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
               let data = item as? Data,
               let savedPass = String(data: data, encoding: .utf8) {
                DispatchQueue.main.async {
                    self.password = savedPass
                    self.handleAction()
                }
            }
        }
    }
}

