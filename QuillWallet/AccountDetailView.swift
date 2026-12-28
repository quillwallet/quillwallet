import SwiftUI

struct AccountDetailView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var keystore = KeystoreManager.shared
    let account: PublicAccountInfo
    @Binding var isPresented: Bool
    
    // 重命名编辑状态
    @State private var isEditingName: Bool = false
    @State private var nameInput: String = ""
    @State private var nameErrorMsg: String? = nil
    
    // 复制地址反馈
    @State private var isAddressCopied: Bool = false
    
    // 私钥安全导出状态
    @State private var isExportExpanded: Bool = false
    @State private var verifyPasswordInput: String = ""
    @State private var isVerifyingPassword: Bool = false
    @State private var revealedPrivateKey: String? = nil
    @State private var keyErrorMsg: String? = nil
    @State private var isKeyCopied: Bool = false
    
    // 移除账户确认弹窗
    @State private var showDeleteConfirm: Bool = false
    
    private var liveAccount: PublicAccountInfo {
        keystore.accounts.first(where: { $0.id == account.id }) ?? account
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // 1. 顶部导航栏
            HStack {
                Button(action: closePage) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)
                
                Spacer()
                Text(i18n.accountDetailTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))
            
            Divider()
            
            // 2. 主体内容区（原生分组卡片风格）
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    accountInfoCard
                    privateKeyExportCard
                    Divider().opacity(0.3)
                    deleteAccountButton
                }
                .padding(16)
            }
        }
        .onDisappear {
            clearSensitiveMemory()
        }
        .alert(i18n.accountDeleteAlertTitle, isPresented: $showDeleteConfirm) {
            Button(i18n.appCancel, role: .cancel) {}
            Button(i18n.accountDeleteComfirm, role: .destructive) {
                try? keystore.deleteAccount(id: liveAccount.id)
                closePage()
            }
        } message: {
            Text(i18n.accountDeleteAlertFormat(liveAccount.name))
        }
    }
    
    // MARK: - 卡片一：紧凑优雅的键值分组卡片（名称 + 地址）
    private var accountInfoCard: some View {
        VStack(spacing: 0) {
            // 第一行：账户名称（支持就地精致切换编辑）
            if isEditingName {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        TextField(i18n.accountNameInputHint, text: $nameInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.subheadline)
                        
                        Button(i18n.appSave) { saveUpdatedName() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(nameInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        
                        Button(i18n.appCancel) {
                            isEditingName = false
                            nameErrorMsg = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    
                    if let err = nameErrorMsg {
                        Text(err)
                            .font(.caption2)
                            .foregroundColor(.red)
                    }
                }
                .padding(12)
            } else {
                Button(action: {
                    nameInput = liveAccount.name
                    nameErrorMsg = nil
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isEditingName = true
                    }
                }) {
                    HStack {
                        Text(i18n.accountNameHint)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(liveAccount.name)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(.primary)
                            Image(systemName: "pencil")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            
            Divider()
                .padding(.horizontal, 12)
            
            // 第二行：以太坊地址（点击整行一键复制完整 42 位地址）
            Button(action: copyFullAddress) {
                HStack {
                    Text(i18n.accountAddressHint)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    HStack(spacing: 6) {
                        Text("\(liveAccount.address.prefix(8))...\(liveAccount.address.suffix(6))")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(isAddressCopied ? .green : .primary)
                        
                        Image(systemName: isAddressCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption2)
                            .foregroundColor(isAddressCopied ? .green : .secondary)
                    }
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(i18n.appCopyAddress)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
    
    
    // - 卡片二：克制干净的私钥导出卡片（点击行展开验密，零啰嗦文案）
    private var privateKeyExportCard: some View {
        VStack(spacing: 0) {
            // 顶部整行按钮（展开 / 收起并清零私钥）
            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isExportExpanded {
                        clearSensitiveMemory()
                        isExportExpanded = false
                    } else {
                        isExportExpanded = true
                    }
                }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    Text(i18n.accountExportKey)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: isExportExpanded ? "chevron.up" : "chevron.right")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 展开区：密码核验 或 明文私钥展示
            if isExportExpanded {
                Divider()
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 10) {
                    if let privKey = revealedPrivateKey {
                        // 1. 简短红字安全警示
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(i18n.accountExportWarn)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.red)

                        // 2. 私钥展示框
                        Text(privKey)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.08))
                            .cornerRadius(8)

                        // 3. 复制私钥按钮
                        Button(action: { copyPrivateKey(privKey) }) {
                            HStack(spacing: 4) {
                                Image(systemName: isKeyCopied ? "checkmark" : "doc.on.doc")
                                Text(isKeyCopied ? i18n.accountCopied : i18n.accountCopyAddress)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(isKeyCopied ? .green : .accentColor)

                    } else {
                        // 密码验证输入框
                        SecureField(i18n.accountRevealHint, text: $verifyPasswordInput)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { verifyAndRevealPrivateKey() }

                        if let err = keyErrorMsg {
                            Text(err)
                                .font(.caption2)
                                .foregroundColor(.red)
                        }

                        Button(action: verifyAndRevealPrivateKey) {
                            if isVerifyingPassword {
                                ProgressView().controlSize(.small)
                                    .frame(maxWidth: .infinity)
                            } else {
                                Text(i18n.accountRevealConfirm)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(verifyPasswordInput.isEmpty || isVerifyingPassword)
                    }
                }
                .padding(12)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    // MARK: - 底部：独立移除账户按钮
    private var deleteAccountButton: some View {
        Button(action: {
            showDeleteConfirm = true
        }) {
            Text(i18n.accountDeleteComfirm)
                .foregroundColor(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    // MARK: - 业务逻辑方法

    private func closePage() {
        clearSensitiveMemory()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func clearSensitiveMemory() {
        revealedPrivateKey = nil
        verifyPasswordInput = ""
        keyErrorMsg = nil
        isKeyCopied = false
    }

    private func saveUpdatedName() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try keystore.updateAccountName(id: liveAccount.id, newName: trimmed)
            withAnimation(.easeInOut(duration: 0.15)) {
                isEditingName = false
                nameErrorMsg = nil
            }
        } catch {
            nameErrorMsg = error.localizedDescription
        }
    }

    private func verifyAndRevealPrivateKey() {
        let pwd = verifyPasswordInput
        guard !pwd.isEmpty else { return }
        isVerifyingPassword = true
        keyErrorMsg = nil

        Task {
            do {
                try await keystore.unlockEnvelope(password: pwd)
                let priv = try keystore.fetchPrivateKey(forAddress: liveAccount.address)
                await MainActor.run {
                    self.isVerifyingPassword = false
                    self.verifyPasswordInput = ""
                    self.revealedPrivateKey = priv
                }
            } catch {
                await MainActor.run {
                    self.isVerifyingPassword = false
                    self.keyErrorMsg = i18n.accountRevealWarn
                }
            }
        }
    }

    private func copyFullAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(liveAccount.address, forType: .string)
        withAnimation { isAddressCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isAddressCopied = false }
        }
    }

    private func copyPrivateKey(_ key: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(key, forType: .string)
        withAnimation { isKeyCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isKeyCopied = false }
        }
    }
}

