import SwiftUI

struct ChangePasswordView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var keystore = KeystoreManager.shared
    @Binding var isPresented: Bool

    @State private var oldPassword: String = ""
    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var isProcessing: Bool = false
    @State private var errorMessage: String?
    @State private var isSuccess: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            // 1. 统一二级页面顶部导航栏
            HStack {
                Button(action: closePage) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(isProcessing)

                Spacer()
                Text(i18n.changePasswordTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).opacity(0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 密码输入表单区
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(i18n.changePasswordOldHint)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        SecureField(i18n.changePasswordOldInputHint, text: $oldPassword)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isProcessing || isSuccess)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 10) {
                        Text(i18n.changePasswordNewHint)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        SecureField(i18n.changePasswordNewInputHint, text: $newPassword)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isProcessing || isSuccess)

                        SecureField(i18n.changePasswordNewConfirmInputHint, text: $confirmPassword)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isProcessing || isSuccess)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    if let err = errorMessage {
                        Text(err)
                            .font(.caption2)
                            .foregroundColor(.red)
                    }

                    if isSuccess {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(i18n.changePasswordSuccess)
                        }
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.green)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding(16)
            }

            Divider()

            // 3. 底部确认保存按钮
            Button(action: handleSaveNewPassword) {
                if isProcessing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(i18n.changePasswordBusying)
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label(i18n.changePasswordConfirm, systemImage: "key.viewfinder")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isProcessing || isSuccess || oldPassword.isEmpty || newPassword.isEmpty || confirmPassword.isEmpty)
            .padding(16)
        }
    }
    
    // MARK: - 校验、修改与同步 Touch ID 逻辑

    private func handleSaveNewPassword() {
        errorMessage = nil

        guard newPassword.count >= 6 else {
            errorMessage = i18n.changePasswordWeakWarn
            return
        }
        guard newPassword == confirmPassword else {
            errorMessage = i18n.changePasswordMismatchWarn
            return
        }
        guard newPassword != oldPassword else {
            errorMessage = i18n.changePasswordNoChangeWarn
            return
        }

        isProcessing = true
        let currentOld = oldPassword
        let targetNew = newPassword

        Task {
            defer {
                DispatchQueue.main.async { self.isProcessing = false }
            }

            do {
                try await keystore.changePassword(oldPassword: currentOld, newPassword: targetNew)

                // 如果开启过 Touch ID 解锁，同步更新钥匙串里保存的解锁密码
                syncBiometricPasswordIfNeeded(newPass: targetNew)

                await MainActor.run {
                    self.oldPassword = ""
                    self.newPassword = ""
                    self.confirmPassword = ""
                    self.isSuccess = true
                }

                // 延迟 1 秒让用户看清成功提示后自动返回设置页
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                await MainActor.run {
                    closePage()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func syncBiometricPasswordIfNeeded(newPass: String) {
        guard UserDefaults.standard.bool(forKey: "quill_biometric_enabled"),
              let data = newPass.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.quillwallet.biometric.pass",
            kSecAttrAccount as String: "vault_unlock_pass"
        ]
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

