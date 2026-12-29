import SwiftUI

struct AccountManageView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var keystore = KeystoreManager.shared
    @Binding var isPresented: Bool
    
    @State private var showImportPage: Bool = false
    @State private var detailAccount: PublicAccountInfo? = nil
    
    var body: some View {
        ZStack {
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
                    Text(i18n.accountTitle)
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showImportPage = true
                        }
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(theme.brandAccent)
                    }
                    .buttonStyle(IconHoverButtonStyle(padding: 2))
                    .help(i18n.accountImport)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(theme.bgSurface.opacity(0.6))
                
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
                
                // 2. 已加密保存的账户卡片列表
                if keystore.accounts.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.system(size: 36))
                            .foregroundStyle(theme.textSecondary.opacity(0.5))
                        Text(i18n.accountEmptyHint)
                            .font(.subheadline)
                            .foregroundStyle(theme.textSecondary)
                        Button(action: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showImportPage = true
                            }
                        }) {
                            Text(i18n.accountImportFist)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                    }
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        // 一体式分组列表结构示例（比独立卡片流干净很多）
                        AdaptiveCard(padding: 4, cornerRadius: 12) {
                            VStack(spacing: 0) {
                                ForEach(Array(keystore.accounts.enumerated()), id: \.element.id) { index, account in
                                    AccountGroupedRow(
                                                        account: account,
                                                        isActive: keystore.currentAccount?.id == account.id,
                                                        onSelect: { switchAccount(to: account) },
                                                        onOpenDetail: {
                                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                                                detailAccount = account
                                                            }
                                                        }
                                                    )
                                    if index < keystore.accounts.count - 1 {
                                        Rectangle()
                                            .fill(theme.divider)
                                            .frame(height: 1)
                                            .padding(.leading, 40)
                                            .padding(.trailing, 8)
                                    }
                                }
                            }
                        }

                    }.padding(16) 
                }
            }
            
            // 3. 二级页面路由 A：独立私钥导入页
            if showImportPage {
                ImportAccountView(isPresented: $showImportPage)
                    .background(theme.bgCanvas)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
            
            // 4. 二级页面路由 B：独立账户详情页
            if let selectedDetail = detailAccount {
                AccountDetailView(
                    account: selectedDetail,
                    isPresented: Binding(
                        get: { detailAccount != nil },
                        set: { if !$0 { detailAccount = nil } }
                    )
                )
                .background(theme.bgCanvas)
                .transition(.move(edge: .trailing))
                .zIndex(3)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }
    
    private struct AccountGroupedRow: View {
        @ObservedObject private var theme = ThemeManager.shared
        let account: PublicAccountInfo
        let isActive: Bool
        let onSelect: () -> Void
        let onOpenDetail: () -> Void
        @State private var isHovered = false

        var body: some View {
            HStack(spacing: 10) {
                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(isActive ? theme.brandAccent : theme.textSecondary.opacity(0.45))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(account.name)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textPrimary)

                        if isActive {
                            Text(I18n.shared.accountSelected)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.green)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.green.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }

                    Text("\(account.address.prefix(8))...\(account.address.suffix(6))")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer()

                Button(action: onOpenDetail) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isHovered ? theme.bgHover : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .help(I18n.shared.accountItemAction)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? theme.bgHover : Color.clear)
            )
            .contentShape(Rectangle())
            .onTapGesture { onSelect() }
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
        }
    }

    
    // MARK: - 交互方法

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func switchAccount(to account: PublicAccountInfo) {
        if server.walletAddress.caseInsensitiveCompare(account.address) != .orderedSame {
            server.broadcastAccountsChanged(newAddress: account.address)
        }
        withAnimation(.easeInOut(duration: 0.15)) {
            keystore.activeAccountID = account.id
        }
    }
}

// MARK: - 单条账户卡片组件（使用统一 InteractiveListCard 单层状态机）
private struct AccountCardRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let account: PublicAccountInfo
    let isActive: Bool
    let onSelect: () -> Void
    let onOpenDetail: () -> Void

    var body: some View {
        InteractiveListCard(
            isSelected: isActive,
            accentColor: Color.green,
            padding: 12,
            cornerRadius: 12,
            onTap: onSelect
        ) { isHovered in
            // 左侧选中状态图标
            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18))
                .foregroundStyle(isActive ? Color.green : theme.textSecondary.opacity(0.45))

            // 中间账户别名与缩略地址
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(account.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)

                    if isActive {
                        Text(I18n.shared.accountSelected)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }

                Text("\(account.address.prefix(8))...\(account.address.suffix(6))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            // 右侧详情按钮（平时透明去框化，悬停到整行卡片时才浮现底色，大幅降低列表视觉噪音）
            Button(action: onOpenDetail) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isHovered ? theme.bgElevated : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .help(I18n.shared.accountItemAction)
        }
    }
}

