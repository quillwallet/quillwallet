import SwiftUI

struct ImportAccountView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var keystore = KeystoreManager.shared
    @Binding var isPresented: Bool

    @State private var nameInput: String = ""
    @State private var privateKeyInput: String = ""
    @State private var errorMsg: String? = nil

    /// 实时推导并预览公钥地址（输入满 64 位有效十六进制私钥时自动显示，防贴错私钥）
    private var previewAddress: String? {
        let clean = privateKeyInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "")
        guard clean.count == 64 else { return nil }
        let derived = EthSignerBridge.deriveAddress(from: clean)
        return (derived.hasPrefix("0x") && derived.count == 42) ? derived : nil
    }

    /// 是否触发了生成临时钱包密语
    private var isSecretGenerateMode: Bool {
        privateKeyInput.trimmingCharacters(in: .whitespacesAndNewlines) == "mint a ghost"
    }

    private var isSubmitDisabled: Bool {
        nameInput.trimmingCharacters(in: .whitespaces).isEmpty ||
        (previewAddress == nil && !isSecretGenerateMode)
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

                Spacer()
                Text(i18n.importTitle)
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

            // 2. 表单内容区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 安全提示条
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.caption)
                            .foregroundStyle(theme.brandAccent)
                        Text(i18n.importInfo)
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.brandAccent.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme.brandAccent.opacity(0.22), lineWidth: 1)
                    )

                    // 统一表单卡片：账户名称 + 以太坊私钥 + 实时推导地址预览
                    AdaptiveCard(padding: 14, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 12) {
                            // 1. 账户名称
                            VStack(alignment: .leading, spacing: 6) {
                                Text(i18n.importNameHint)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(theme.textSecondary)

                                ThemedTextField(
                                    placeholder: i18n.importNameInputHint,
                                    text: $nameInput,
                                    useCanvasBackground: true
                                )
                            }

                            Rectangle()
                                .fill(theme.divider)
                                .frame(height: 1)

                            // 2. 64 位十六进制私钥输入
                            VStack(alignment: .leading, spacing: 6) {
                                Text(i18n.importKeyHint)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(theme.textSecondary)

                                ThemedSecureField(
                                    placeholder: i18n.importKeyInputHint,
                                    text: $privateKeyInput
                                )

                                // 实时地址推导预览
                                if let addr = previewAddress {
                                    HStack(spacing: 4) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.green)
                                        Text(String(format: i18n.importDeriveFormat, String(addr.prefix(8)), String(addr.suffix(6))))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Color.green)
                                    }
                                    .padding(.top, 2)
                                }
                            }
                        }
                    }

                    if let err = errorMsg {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err)
                        }
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 4)
                    }

                    // 确认导入主按钮
                    Button(action: handleConfirm) {
                        Text(isSecretGenerateMode ? i18n.importMagicConfirm : i18n.importConfirm)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
                    .disabled(isSubmitDisabled)
                    .opacity(isSubmitDisabled ? 0.45 : 1.0)

                    if isSecretGenerateMode {
                        FloatingEmojiBadge(emoji: "👻")
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(16)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
        .onDisappear {
            privateKeyInput = ""
        }
    }

    private func handleConfirm() {
        if !isSecretGenerateMode {
            handleImport()
            return
        }

        // 密语模式：调用 createEnvelope 生成随机密钥并回填到输入框供预览
        errorMsg = nil
        Task {
            if case .success(let envelope) = await EthSignerBridge.createEnvelope(password: UUID().uuidString) {
                privateKeyInput = "0x" + envelope.masterKeyHex
            }
        }
    }

    private func handleImport() {
        errorMsg = nil
        do {
            _ = try keystore.addAccount(name: nameInput, privateKeyHex: privateKeyInput)
            privateKeyInput = ""
            closePage()
        } catch {
            errorMsg = error.localizedDescription
        }
    }

    private func closePage() {
        privateKeyInput = ""
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

struct FloatingEmojiBadge: View {
    let emoji: String
    @State private var isFloating = false

    var body: some View {
        Text(emoji)
            .font(.system(size: 36))
            .offset(y: isFloating ? -5 : 4)
            .rotationEffect(.degrees(isFloating ? 6 : -6))
            .scaleEffect(isFloating ? 1.06 : 0.96)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .onAppear {
                withAnimation(
                    .easeInOut(duration: 1.2)
                    .repeatForever(autoreverses: true)
                ) {
                    isFloating = true
                }
            }
    }
}

