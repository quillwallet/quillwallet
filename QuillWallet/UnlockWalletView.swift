import SwiftUI
import LocalAuthentication

struct UnlockWalletView: View {
    @ObservedObject private var usbMonitor = USBStorageMonitor.shared
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var keystore = KeystoreManager.shared
    
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var isProcessing: Bool = false
    @State private var errorMessage: String?
    
    private var isCreatingNewVault: Bool {
        !keystore.hasInitializedVault
    }
    
    private var isSubmitDisabled: Bool {
        isProcessing || password.isEmpty || (isCreatingNewVault && confirmPassword.isEmpty)
    }
    
    var body: some View {
        VStack(spacing: 20) {
            VStack{
                USBModeSwitchCard()
            }.padding(.top, 16)
            
            Spacer()
            
            if isCreatingNewVault {
                CreateWalletCard()
            } else {
                UnlockWalletCard()
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }
    
    @ViewBuilder
    private func UnlockWalletCard() -> some View {
        // 1. 顶部品牌安全图标与标题
        VStack(spacing: 10) {
            Circle()
                .fill(theme.brandAccent.opacity(0.14))
                .frame(width: 58, height: 58)
                .overlay(
                    Circle().strokeBorder(theme.brandAccent.opacity(0.05), lineWidth: 0.5)
                )
                .overlay(
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                )
            
            Text(i18n.appName)
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(theme.textPrimary)
            
            Text(i18n.lockOpenHint)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
        
        // 2. 密码输入表单区
        VStack(spacing: 10) {
            ThemedSecureField(
                placeholder: i18n.lockInputPassword,
                text: $password
            ) {
                handleActionUnlock()
            }
            .frame(width: 240)
            .disabled(isProcessing)
            
            if let err = errorMessage {
                Text(formatError(err))
                    .font(.caption2)
                    .foregroundStyle(Color.red)
                    .multilineTextAlignment(.center)
                    .frame(width: 240)
            }
        }
        
        // 3. 主操作按钮（创建或解锁）
        VStack(spacing: 12) {
            Button(action: handleActionUnlock ) {
                Group {
                    if isProcessing {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(theme.primaryBtnText)
                            Text(i18n.lockUnlocking)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    } else {
                        Text(i18n.lockUnlockConfirm)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                }
                .frame(width: 240, height: 34)
            }
            .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            .disabled(isSubmitDisabled)
            .opacity(isSubmitDisabled ? 0.45 : 1.0)
            
            // Touch ID 快捷入口
            if hasSavedBiometricPassword {
                Button(action: unlockWithTouchID) {
                    Label(i18n.lockUseTouchId, systemImage: "touchid")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(IconHoverButtonStyle())
                .disabled(isProcessing)
            }
        }
        
    }
    
    private func handleActionUnlock() {
        errorMessage = nil
        isProcessing = true
        let inputPass = password

        Task {
            defer {
                DispatchQueue.main.async { self.isProcessing = false }
            }

            do {
                try await keystore.unlockEnvelope(password: inputPass)
                
                savePasswordForTouchID(inputPass)
                await MainActor.run {
                    self.resetStateAndUnlock()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    @ViewBuilder
    private func CreateWalletCard() -> some View {
        // 1. 顶部品牌安全图标与标题
        VStack(spacing: 10) {
            Circle()
                .fill(theme.brandAccent.opacity(0.14))
                .frame(width: 58, height: 58)
                .overlay(
                    Circle().strokeBorder(theme.brandAccent.opacity(0.05), lineWidth: 0.5)
                )
                .overlay(
                    Image(systemName: "shield.checkerboard")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                )
            
            Text(i18n.lockCreateWallet)
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(theme.textPrimary)
            
            Text(i18n.lockCreateHint)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
        
        // 2. 密码输入表单区
        VStack(spacing: 10) {
            ThemedSecureField(
                placeholder: i18n.lockNewPassword,
                text: $password
            ) {
                handleActionCreate()
            }
            .frame(width: 240)
            .disabled(isProcessing)
            
            ThemedSecureField(
                placeholder: i18n.lockConfirmPassword,
                text: $confirmPassword
            ) {
                handleActionCreate()
            }
            .frame(width: 240)
            .disabled(isProcessing)
            
            if let err = errorMessage {
                Text(formatError(err))
                    .font(.caption2)
                    .foregroundStyle(Color.red)
                    .multilineTextAlignment(.center)
                    .frame(width: 240)
            }
        }
        
        // 3. 主操作按钮（创建或解锁）
        VStack(spacing: 12) {
            Button(action: handleActionCreate ) {
                Group {
                    if isProcessing {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(theme.primaryBtnText)
                            Text(i18n.lockCreating)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    } else {
                        Text(i18n.lockCreateConfirm )
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                }
                .frame(width: 240, height: 34)
            }
            .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            .disabled(isSubmitDisabled)
            .opacity(isSubmitDisabled ? 0.45 : 1.0)
        }
    }
    
    // format error string
    private func formatError(_ message: String) -> String {
        let permissionKeywords = [
            "permission to view",   // 英文系统：读取无权限
            "permission to save",   // 英文系统：写入无权限
            "permission denied",    // 底层 POSIX 无权限
            "没有权限"               // 中文系统：读写无权限
        ]
        let lowercased = message.lowercased()
        if permissionKeywords.contains(where: { lowercased.contains($0) }) {
            return i18n.lockUSBAccessWarn
        }
        return message
    }
    
    // MARK: - 核心创建与解锁逻辑

    private func handleActionCreate() {
        errorMessage = nil
        
        guard password.count >= 6 else {
            errorMessage = i18n.lockWeakPasswordWarn
            return
        }
        guard password == confirmPassword else {
            errorMessage = i18n.lockPasswordMatchWarn
            return
        }

        isProcessing = true
        let inputPass = password

        Task {
            defer {
                DispatchQueue.main.async { self.isProcessing = false }
            }

            do {
                try await keystore.createEnvelope(password: inputPass)
                
                await MainActor.run {
                    self.resetStateAndUnlock()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func resetStateAndUnlock() {
        self.password = ""
        self.confirmPassword = ""
        self.server.isUnlocked = true
        self.server.resetAutoLockTimer()
    }

    // MARK: - Touch ID 生物识别辅助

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
                    self.handleActionUnlock()
                }
            }
        }
    }
    
    @ViewBuilder
    private func USBModeSwitchCard() -> some View {
        if usbMonitor.isUSBAvailable {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(
                    get: { keystore.isUSBMode },
                    set: { enabled in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if enabled {
                                keystore.initUSBMode()
                            } else {
                                keystore.initLocalMode()
                            }
                        }
                    }
                )) {
                    Label(i18n.lockUSBModeTitle, systemImage: "externaldrive.fill")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(theme.brandAccent)
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Text(i18n.lockUSBModeSubtitle)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(0)
            .frame(width: 240)
        }
    }
}
