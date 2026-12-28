import SwiftUI

struct AccountManageView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var keystore = KeystoreManager.shared
    @Binding var isPresented: Bool

    @State private var showImportPage: Bool = false
    @State private var detailAccount: PublicAccountInfo? = nil

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // 1. 统一的二级页面顶部导航栏
                HStack {
                    Button(action: closePage) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text(i18n.appNavBack)
                        }
                    }
                    .buttonStyle(.borderless)

                    Spacer()
                    Text(i18n.accountTitle).font(.headline)
                    Spacer()

                    // 右上角“+”号进入独立私钥导入页面
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showImportPage = true
                        }
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.subheadline)
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.borderless)
                    .help(i18n.accountImport)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.secondary.opacity(0.05))

                Divider()

                // 2. 已加密保存的账户卡片列表（占满完整窗口高度）
                if keystore.accounts.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary.opacity(0.6))
                        Text(i18n.accountEmptyHint)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Button(i18n.accountImportFist) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showImportPage = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(keystore.accounts) { account in
                                AccountCardRow(
                                    account: account,
                                    isActive: keystore.currentAccount?.id == account.id,
                                    onSelect: { switchAccount(to: account) },
                                    onOpenDetail: {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                            detailAccount = account
                                        }
                                    }
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }

            // 3. 二级页面路由 A：独立私钥导入页
            if showImportPage {
                ImportAccountView(isPresented: $showImportPage)
                    .background(Color(nsColor: .textBackgroundColor))
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }

            // 4. 二级页面路由 B：独立账户详情页（支持重命名、验密导出私钥、安全移除账户）
            if let selectedDetail = detailAccount {
                AccountDetailView(
                    account: selectedDetail,
                    isPresented: Binding(
                        get: { detailAccount != nil },
                        set: { if !$0 { detailAccount = nil } }
                    )
                )
                .background(Color(nsColor: .textBackgroundColor))
                .transition(.move(edge: .trailing))
                .zIndex(3)
            }
        }
    }

    // MARK: - 交互方法

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func switchAccount(to account: PublicAccountInfo) {
        // 通知浏览器插件同步更新
        if server.walletAddress.caseInsensitiveCompare(account.address) != .orderedSame {
            server.broadcastAccountsChanged(newAddress: account.address)
        }
        // 本地钱包切换到当前选择
        withAnimation(.easeInOut(duration: 0.15)) {
            keystore.activeAccountID = account.id
        }
    }
}

// MARK: - 单条账户卡片组件（仅展示不含私钥的公开元数据）
private struct AccountCardRow: View {
    let account: PublicAccountInfo
    let isActive: Bool
    let onSelect: () -> Void
    let onOpenDetail: () -> Void

    @State private var isCopied = false

    var body: some View {
        HStack(spacing: 10) {
            // 左侧选中状态圆点图标
            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(isActive ? .green : .secondary.opacity(0.4))

            // 中间账户别名与缩略地址（点击整块区域秒切当前账户）
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(account.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    if isActive {
                        Text(I18n.shared.accountSelected)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.12))
                            .cornerRadius(4)
                    }
                }
                Text("\(account.address.prefix(8))...\(account.address.suffix(6))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect()
            }

            // 右侧复制地址与进入详情按钮（彻底隔离直接删除）
            HStack(spacing: 8) {
                Button(action: onOpenDetail) {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.secondary.opacity(0.08))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help(I18n.shared.accountItemAction)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isActive ? Color.green.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

