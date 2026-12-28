import SwiftUI

struct TokenAsset: Identifiable {
    let id = UUID()
    let symbol: String
    let name: String
    let balance: String
    let usdValue: String
    let iconName: String
}

struct HomeWalletView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @State private var isCopied = false
    // 在 HomeWalletView 顶部添加状态变量：
    @State private var showAccountManage = false
    // 1. 在 HomeWalletView 顶部新增状态：
    @State private var showSendTransfer = false
    @State private var showSettings = false // 新增：控制设置页面显示
    // 2. 控制显示代币列表
    @ObservedObject var datastore = DatastoreManager.shared
    @State private var showTokenManage = false
    @State private var isRefreshing: Bool = false
    
    // 3. 控制显示网络切换
    @State private var showNetworkPopover = false
    @State private var showNetworkManage = false
    
    // 4. 引导添加账户
    @State private var showImportAccount = false

    var body: some View {
        Group {
            if showAccountManage {
                AccountManageView(server: server, isPresented: $showAccountManage)
                // 进入时从右侧滑入，退出时向右滑出
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showImportAccount {
                ImportAccountView(isPresented: $showImportAccount)
                    .background(Color(nsColor: .textBackgroundColor))
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showSendTransfer {
                SendTransferView(server: server, isPresented: $showSendTransfer)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showSettings {
                SettingsView(server: server, isPresented: $showSettings)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showTokenManage {
                TokenManageView(isPresented: $showTokenManage)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showNetworkManage {
                NetworkManagementView(isPresented: $showNetworkManage)
                .transition(.move(edge: .trailing))
                .zIndex(2)
            } else {
                homeContentView
                    .transition(.opacity) // 保持干净，仅在明确触发 withAnimation 时滑动
                    .zIndex(1)
                    .overlay(alignment: .topLeading) {
                        if showNetworkPopover {
                            networkSwitchCard
                        }
                    }
                    // 刷新资产余额
                    .task(id: "\(server.currentChain.chainId)_\(server.walletAddress)") {
                        await loadCurrentBalances(isManual: balanceMap.isEmpty)
                    }
            }
        }
    }
    
    private func loadCurrentBalances(isManual: Bool = false) async {
        guard let account = server.currentAccount else { return }
        let chain = datastore.currentChain
        
        if isManual {
            isRefreshing = true
        }
        defer { isRefreshing = false }

        await datastore.refreshNativeBalance(chain: chain, owner: account.address)
        await datastore.refreshERC20Balances(chain: chain, owner: account.address)
    }

    private func copyAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(server.walletAddress, forType: .string)
        withAnimation { isCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isCopied = false }
        }
    }
    
    // 网络选择卡片
    private var networkSwitchCard: some View {
        ZStack(alignment: .top) {
            // 全屏透明点击遮罩，点击空白区域自动收起菜单
            Color.black.opacity(0.05)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        showNetworkPopover = false
                    }
                }

            NetworkDropdownCard(
                server: server,
                isPresented: $showNetworkPopover,
                onOpenManagement: {
                    showNetworkManage = true
                }
            )
            .padding(.top, 44) // 保持在顶部栏正下方，去掉 .padding(.leading, 16) 即自动水平居中
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }
    
    // 原来的主页代码全部放在这里，保持一级缩进，不用包在 else 里
    private var homeContentView: some View {
        VStack(spacing: 0) {
            // 1. 顶部网络状态与退出栏
            HStack {
                Button(action: {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        showNetworkPopover.toggle()
                    }
                }) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text(server.currentChain.name)
                            .font(.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                            .rotationEffect(.degrees(showNetworkPopover ? 180 : 0))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.12))
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showAccountManage = true
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "key.horizontal")
                        Text(i18n.homeAccountManage)
                    }
                    .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showSettings = true
                    }
                }) {
                    Image(systemName: "gearshape.fill")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.borderless)
                .help(i18n.homeSetting)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
            
            // 2. 账户信息与总资产卡片
            if server.currentAccount == nil {
                emptyAccountsView
            } else {
                accountDetailView
            }
            
            Divider()
            
            // get tokens by chain
            let visibleTokens = datastore.visibleTokens(server.currentChain.chainId)
            let visibleCount  = visibleTokens.count
            
            // 3. 代币资产明细列表
            HStack {
                // 左侧：标题 + 数量小徽章
                HStack(spacing: 6) {
                    Text("Tokens")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)

                    Text("\(visibleCount)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                }

                Spacer()
                
                // 1. 新增的手动刷新小按钮（放在“管理”左边，有账户时显示）
                if server.currentAccount != nil {
                    Button(action: {
                            Task { await loadCurrentBalances(isManual: true) }
                    }) {
                        ZStack {
                            if isRefreshing {
                                ProgressView()
                                    .controlSize(.mini)
                                    .transition(.opacity)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .transition(.opacity)
                            }
                        }
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                        .animation(.easeInOut(duration: 0.2), value: isRefreshing)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                    .help(i18n.homeRefreshBalances)
                }

                // 右侧：带图标的极简微胶囊管理按钮
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showTokenManage = true
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .semibold))
                        Text(i18n.homeTokenManage)
                            .font(.caption2)
                            .fontWeight(.medium)
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 2)

            
            // 渲染列表
            List(visibleTokens) { token in
                let balanceMap = self.balanceMap
                let info = balanceMap[token.contractAddress.lowercased()]
                HStack(spacing: 12) {
                    Image(systemName: token.displayIcon)
                        .font(.title3)
                        .foregroundColor(.accentColor)
                        .frame(width: 28, height: 28)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(token.symbol)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        Text(token.name)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(info?.balance ?? "0.00") \(token.symbol)")
                            .font(.system(.subheadline, design: .default))
                            .fontWeight(.medium)
                            .monospacedDigit()
                        Text("\(info?.usdValue ?? "0.00") USD")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            .listStyle(.plain)
            .scrollIndicators(ScrollIndicatorVisibility.hidden)

            // 4. 底部状态提示
            HStack {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.caption2)
                    .foregroundColor(.green)
                Text(i18n.homeServerStatus)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.secondary.opacity(0.05))
        }
    }
    
    /// 便捷重载：直接获取当前激活链与当前激活账户的原生主币持仓
    var nativeBalance: TokenBalanceInfo {
        guard let owner = server.currentAccount else {
            return TokenBalanceInfo(balance: "0.00", usdValue: "")
        }
        return datastore.getNativeBalance(server.currentChain.chainId, accountAddress: owner.address)
    }
    
    var balanceMap: [String: TokenBalanceInfo] {
        return datastore.getTokenBalanceMap(server.currentChain.chainId, accountAddress: server.walletAddress)
    }
    
    private var accountDetailView: some View {
        VStack(spacing: 6) {
            Text(i18n.homeTouchIdStatus)
                .font(.caption)
                .foregroundColor(.secondary)
            
            
            
            Text("\(nativeBalance.balance) \(server.currentChain.symbol)")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            
            // 地址复制胶囊按钮
            Button(action: copyAddress) {
                HStack(spacing: 6) {
                    Text(server.shortAddress)
                        .font(.system(.caption, design: .monospaced))
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundColor(isCopied ? .green : .secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            
            // 3. 在 homeContentView 的地址复制按钮下方，加上“转账”按钮：
            Button(action: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                    showSendTransfer = true
                }
            }) {
                Label(i18n.homeTransfer, systemImage: "arrow.up.right")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .frame(width: 120)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 6)
        }
        .padding(.vertical, 12)
    }
    
    // 空状态引导卡片
    private var emptyAccountsView: some View {
        VStack(spacing: 10) {
            // 2. 居中的主副标题
            VStack(spacing: 4) {
                Text(i18n.homeEmptyHint)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Text(i18n.homeImportHint)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            // 3. 轻量胶囊引导标签
            Button(action: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                    showImportAccount = true
                }
            }) {
                Text(i18n.homeImportConfirm)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Color.accentColor)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

