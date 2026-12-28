import SwiftUI

struct ImportAccountView: View {
    @ObservedObject private var i18n = I18n.shared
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

                Spacer()
                Text(i18n.importTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 表单内容区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 安全提示条
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundColor(.accentColor)
                        Text(i18n.importInfo)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.08))
                    .cornerRadius(8)

                    // 卡片一：账户备注名称
                    // 统一表单卡片：账户名称 + 以太坊私钥 + 实时推导地址预览
                    VStack(alignment: .leading, spacing: 12) {
                        // 1. 账户名称
                        VStack(alignment: .leading, spacing: 6) {
                            Text(i18n.importNameHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.secondary)

                            TextField(i18n.importNameInputHint, text: $nameInput)
                                .textFieldStyle(.roundedBorder)
                        }

                        Divider().opacity(0.3)

                        // 2. 64 位十六进制私钥输入
                        VStack(alignment: .leading, spacing: 6) {
                            Text(i18n.importKeyHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.secondary)

                            SecureField(i18n.importKeyInputHint, text: $privateKeyInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.caption, design: .monospaced))

                            // 实时地址推导预览（输入合法私钥瞬间自动亮出）
                            if let addr = previewAddress {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                    Text(String(format: i18n.importDeriveFormat, String(addr.prefix(8)), String(addr.suffix(6))))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.green)
                                }
                                .padding(.top, 2)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    
                    if let err = errorMsg {
                        Text(err)
                            .font(.caption2)
                            .foregroundColor(.red)
                            .padding(.horizontal, 4)
                    }

                    // 确认导入主按钮
                    Button(action: handleConfirm) {
                                        Text(isSecretGenerateMode ? i18n.importMagicConfirm : i18n.importConfirm)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(nameInput.trimmingCharacters(in: .whitespaces).isEmpty ||
                              (previewAddress == nil && !isSecretGenerateMode ))
                    
                    if isSecretGenerateMode {
                        FloatingEmojiBadge(emoji: "👻") // 或换成 "🪄" / "🐇"
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(16)
            }
        }
        // 离开页面时立即清空私钥输入框内存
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
                privateKeyInput = "0x"+envelope.masterKeyHex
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
