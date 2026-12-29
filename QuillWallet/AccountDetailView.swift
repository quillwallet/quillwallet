import SwiftUI

struct AccountDetailView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var keystore = KeystoreManager.shared
    let account: PublicAccountInfo
    @Binding var isPresented: Bool
    
    @State private var isEditingName: Bool = false
    @State private var nameInput: String = ""
    @State private var nameErrorMsg: String? = nil
    
    @State private var isAddressCopied: Bool = false
    
    @State private var isExportExpanded: Bool = false
    @State private var verifyPasswordInput: String = ""
    @State private var isVerifyingPassword: Bool = false
    @State private var revealedPrivateKey: String? = nil
    @State private var keyErrorMsg: String? = nil
    @State private var isKeyCopied: Bool = false
    
    @State private var showDeleteConfirm: Bool = false
    
    private var liveAccount: PublicAccountInfo {
        keystore.accounts.first(where: { $0.id == account.id }) ?? account
    }
    
    private var isNameSaveDisabled: Bool {
        nameInput.trimmingCharacters(in: .whitespaces).isEmpty
    }
    
    private var isVerifyDisabled: Bool {
        verifyPasswordInput.isEmpty || isVerifyingPassword
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // 1. 顶部导航栏（紧凑高度）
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
                Text(i18n.accountDetailTitle)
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
            
            // 2. 主体内容区
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    accountInfoCard
                    privateKeyExportCard
                    
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                        .padding(.vertical, 2)
                    
                    deleteAccountButton
                }
                .padding(16)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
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
    
    // MARK: - 卡片一：账户信息分组卡片（名称 + 地址）
    private var accountInfoCard: some View {
        AdaptiveCard(padding: 0, cornerRadius: 12) {
            VStack(spacing: 0) {
                if isEditingName {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            ThemedTextField(
                                placeholder: i18n.accountNameInputHint,
                                text: $nameInput,
                                font: .subheadline,
                                useCanvasBackground: true
                            )
                            
                            Button(action: saveUpdatedName) {
                                Text(i18n.appSave)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(PrimaryButtonStyle(cornerRadius: 7))
                            .disabled(isNameSaveDisabled)
                            .opacity(isNameSaveDisabled ? 0.45 : 1.0)
                            
                            Button(action: {
                                isEditingName = false
                                nameErrorMsg = nil
                            }) {
                                Text(i18n.appCancel)
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 7))
                        }
                        
                        if let err = nameErrorMsg {
                            Text(err)
                                .font(.caption2)
                                .foregroundStyle(Color.red)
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
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Text(liveAccount.name)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(theme.textPrimary)
                                Image(systemName: "pencil")
                                    .font(.caption2)
                                    .foregroundStyle(theme.textSecondary)
                            }
                        }
                        .padding(12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
                    .padding(.horizontal, 12)
                
                Button(action: copyFullAddress) {
                    HStack {
                        Text(i18n.accountAddressHint)
                            .font(.subheadline)
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        HStack(spacing: 6) {
                            Text("\(liveAccount.address.prefix(8))...\(liveAccount.address.suffix(6))")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(isAddressCopied ? Color.green : theme.textPrimary)
                            
                            Image(systemName: isAddressCopied ? "checkmark" : "doc.on.doc")
                                .font(.caption2)
                                .foregroundStyle(isAddressCopied ? Color.green : theme.textSecondary)
                        }
                    }
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(i18n.appCopyAddress)
            }
        }
    }
    
    // MARK: - 卡片二：私钥安全导出卡片
    private var privateKeyExportCard: some View {
        AdaptiveCard(padding: 0, cornerRadius: 12) {
            VStack(spacing: 0) {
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
                            .foregroundStyle(theme.textPrimary)
                        Text(i18n.accountExportKey)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(theme.textPrimary)
                        Spacer()
                        Image(systemName: isExportExpanded ? "chevron.up" : "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                if isExportExpanded {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                        .padding(.horizontal, 12)
                    
                    VStack(alignment: .leading, spacing: 10) {
                        if let privKey = revealedPrivateKey {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text(i18n.accountExportWarn)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.red)
                            
                            Text(privKey)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                                .textSelection(.enabled)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(theme.bgCanvas)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(theme.borderSubtle, lineWidth: 1)
                                )
                            
                            Button(action: { copyPrivateKey(privKey) }) {
                                HStack(spacing: 5) {
                                    Image(systemName: isKeyCopied ? "checkmark" : "doc.on.doc")
                                    Text(isKeyCopied ? i18n.accountCopied : i18n.accountCopyAddress)
                                }
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(isKeyCopied ? Color.green : theme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                            }
                            .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))
                            
                        } else {
                            ThemedSecureField(
                                placeholder: i18n.accountRevealHint,
                                text: $verifyPasswordInput
                            ) {
                                verifyAndRevealPrivateKey()
                            }
                            
                            if let err = keyErrorMsg {
                                Text(err)
                                    .font(.caption2)
                                    .foregroundStyle(Color.red)
                            }
                            
                            Button(action: verifyAndRevealPrivateKey) {
                                Group {
                                    if isVerifyingPassword {
                                        ThemedProgressView(size: 13, color: theme.primaryBtnText)
                                    } else {
                                        Text(i18n.accountRevealConfirm)
                                            .font(.caption)
                                            .fontWeight(.semibold)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                            }
                            .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                            .disabled(isVerifyDisabled)
                            .opacity(isVerifyDisabled ? 0.45 : 1.0)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }
    
    // MARK: - 底部：独立移除账户按钮
    private var deleteAccountButton: some View {
        Button(action: {
            showDeleteConfirm = true
        }) {
            Text(i18n.accountDeleteComfirm)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(Color.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 10))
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

