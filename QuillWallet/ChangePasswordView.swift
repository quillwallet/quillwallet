import SwiftUI

struct ChangePasswordView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var keystore = KeystoreManager.shared
    @Binding var isPresented: Bool

    @State private var oldPassword: String = ""
    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var isProcessing: Bool = false
    @State private var errorMessage: String?
    @State private var isSuccess: Bool = false

    private var isSubmitDisabled: Bool {
        isProcessing || isSuccess || oldPassword.isEmpty || newPassword.isEmpty || confirmPassword.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // 1. 统一二级页面顶部导航栏（紧凑高度）
            HStack {
                Button(action: closePage) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                        Text(i18n.appNavBack)
                            .font(.subheadline)
                    }
                    .foregroundStyle(theme.textPrimary)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 2))
                .disabled(isProcessing)

                Spacer()
                Text(i18n.changePasswordTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text(i18n.appNavBack)
                }
                .padding(2)
                .hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 密码输入表单区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    AdaptiveCard(padding: 12, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(i18n.changePasswordOldHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.textSecondary)

                            ThemedSecureField(
                                placeholder: i18n.changePasswordOldInputHint,
                                text: $oldPassword
                            )
                            .disabled(isProcessing || isSuccess)
                        }
                    }

                    AdaptiveCard(padding: 12, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(i18n.changePasswordNewHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.textSecondary)

                            ThemedSecureField(
                                placeholder: i18n.changePasswordNewInputHint,
                                text: $newPassword
                            )
                            .disabled(isProcessing || isSuccess)

                            ThemedSecureField(
                                placeholder: i18n.changePasswordNewConfirmInputHint,
                                text: $confirmPassword
                            )
                            .disabled(isProcessing || isSuccess)
                        }
                    }

                    if let err = errorMessage {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err)
                        }
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 4)
                    }

                    if isSuccess {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(i18n.changePasswordSuccess)
                        }
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.green)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.green.opacity(0.3), lineWidth: 1)
                        )
                    }
                }
                .padding(16)
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 3. 底部确认保存按钮
            Button(action: handleSaveNewPassword) {
                Group {
                    if isProcessing {
                        HStack(spacing: 6) {
                            ThemedProgressView(size: 13, color: theme.primaryBtnText)
                            Text(i18n.changePasswordBusying)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    } else {
                        Label(i18n.changePasswordConfirm, systemImage: "key.viewfinder")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }
            .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            .disabled(isSubmitDisabled)
            .opacity(isSubmitDisabled ? 0.45 : 1.0)
            .padding(16)
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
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
                syncBiometricPasswordIfNeeded(newPass: targetNew)

                await MainActor.run {
                    self.oldPassword = ""
                    self.newPassword = ""
                    self.confirmPassword = ""
                    self.isSuccess = true
                }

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

