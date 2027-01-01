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
    @ObservedObject private var keystore = KeystoreManager.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @State private var isCopied = false
    @State private var showAccountManage = false
    @State private var showSendTransfer = false
    @State private var showSettings = false
    @ObservedObject var datastore = DatastoreManager.shared
    @State private var showTokenManage = false
    @State private var isRefreshing: Bool = false
    @State private var showNetworkPopover = false
    @State private var showNetworkManage = false
    @State private var showImportAccount = false
    
    // token detail page
    @State private var showTokenDetail = false
    @State private var selectedDetailToken: ERC20Token? = nil
    
    var body: some View {
        Group {
            if showAccountManage {
                AccountManageView(server: server, isPresented: $showAccountManage)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showImportAccount {
                ImportAccountView(isPresented: $showImportAccount)
                    .background(theme.bgCanvas)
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
            } else if showTokenDetail, let detailToken = selectedDetailToken {
                TokenDetailView(
                    server: server, token: detailToken, isPresented: $showTokenDetail
                )
                .transition(.move(edge: .trailing))
                .zIndex(2)
            } else {
                homeContentView
                    .transition(.opacity)
                    .zIndex(1)
                    .overlay(alignment: .topLeading) {
                        if showNetworkPopover {
                            networkSwitchCard
                        }
                    }
                    .task(id: "\(server.currentChain.chainId)_\(server.walletAddress)") {
                        await loadCurrentBalances(isManual: balanceMap.isEmpty)
                    }
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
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
    
    private var networkSwitchCard: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.18)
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
            .padding(.top, 44)
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }
    
    private var homeContentView: some View {
        VStack(spacing: 0) {
            // 1. 顶部网络状态与账户管理栏
            HStack(spacing: 8) {
                Button(action: {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        showNetworkPopover.toggle()
                    }
                }) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 7, height: 7)
                        Text(server.currentChain.name)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .rotationEffect(.degrees(showNetworkPopover ? 180 : 0))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 14))

                Spacer()
                
                // USB mode
                USBModeStatusBadge()

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showAccountManage = true
                    }
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "key.horizontal")
                            .font(.system(size: 11))
                        Text(i18n.homeAccountManage)
                            .font(.caption)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showSettings = true
                    }
                }) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(IconHoverButtonStyle())
                .help(i18n.homeSetting)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            // 2. 账户信息与总资产卡片
            if server.currentAccount == nil {
                emptyAccountsView
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            } else {
                accountDetailView
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 获取当前链代币
            let visibleTokens = datastore.visibleTokens(server.currentChain.chainId)
            let visibleCount = visibleTokens.count

            // 3. 代币资产列表标题栏
            HStack {
                HStack(spacing: 6) {
                    Text("Tokens")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)

                    Text("\(visibleCount)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.bgElevated)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().strokeBorder(theme.borderSubtle, lineWidth: 1)
                        )
                }

                Spacer()

                if server.currentAccount != nil {
                    Button(action: {
                        Task { await loadCurrentBalances(isManual: true) }
                    }) {
                        ZStack {
                            if isRefreshing {
                                ThemedProgressView(size: 11)
                                    .transition(.opacity)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(theme.textSecondary)
                                    .transition(.opacity)
                            }
                        }
                        .frame(width: 18, height: 18)
                        .animation(.easeInOut(duration: 0.2), value: isRefreshing)
                    }
                    .buttonStyle(IconHoverButtonStyle(padding: 2))
                    .disabled(isRefreshing)
                    .help(i18n.homeRefreshBalances)
                }

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showTokenManage = true
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .semibold))
                        Text(i18n.homeTokenManage)
                            .font(.caption2)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 12))
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
            
            // 代币滚动列表
    ScrollView {
        LazyVStack(spacing: 0) {
            let currentBalanceMap = self.balanceMap
            ForEach(Array(visibleTokens.enumerated()), id: \.element.id) { index, token in
                let info = currentBalanceMap[token.contractAddress.lowercased()]

                TokenRowView (
                    token: token,
                    info: info,
                    onTap: {
                        selectedDetailToken = token
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showTokenDetail = true
                        }
                    }
                )

                if index < visibleTokens.count - 1 {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                        .padding(.leading, 60)
                        .padding(.trailing, 16)
                }
            }
        }
        .padding(.bottom, 8)
    }
    .scrollIndicators(.hidden)

        // 4. 底部状态栏
        VStack(spacing: 0) {
            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            HStack(spacing: 6) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.caption2)
                    .foregroundStyle(Color.green)
                Text(i18n.homeServerStatus)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(theme.bgSurface.opacity(0.6))
        }
    }
}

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
        VStack(spacing: 8) {
            Text(i18n.homeTouchIdStatus)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            Text("\(nativeBalance.balance) \(server.currentChain.symbol)")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(theme.textPrimary)
                .monospacedDigit()

            Button(action: copyAddress) {
                HStack(spacing: 6) {
                    Text(server.shortAddress)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(isCopied ? Color.green : theme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
            }
            .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))

            Button(action: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                    showSendTransfer = true
                }
            }) {
                Label(i18n.homeTransfer, systemImage: "arrow.up.right")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .frame(width: 136, height: 32)
            }
            .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            .padding(.top, 4)
        }
        .padding(.vertical, 14)
    }

    private var emptyAccountsView: some View {
        AdaptiveCard(padding: 20, cornerRadius: 12) {
            VStack(spacing: 10) {
                VStack(spacing: 4) {
                    Text(i18n.homeEmptyHint)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)

                    Text(i18n.homeImportHint)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showImportAccount = true
                    }
                }) {
                    Text(i18n.homeImportConfirm)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(PrimaryButtonStyle(cornerRadius: 14))
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    @ViewBuilder
    private func USBModeStatusBadge() -> some View {
        if keystore.isUSBMode {
            Menu {
                if let usbURL = USBStorageMonitor.shared.usbVolumeURL {
                    Button {
                        do {
                            try NSWorkspace.shared.unmountAndEjectDevice(at: usbURL)
                        } catch {
                            print("Eject USB fail: \(error.localizedDescription)")
                        }
                    } label: {
                        Label(i18n.homeExitUSB, systemImage: "eject.fill")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("USB")
                        .font(.caption2)
                        .fontWeight(.medium)
                }
                .foregroundStyle(theme.brandAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(theme.brandAccent.opacity(0.12))
                .clipShape(Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }
}

private struct TokenRowView: View {
    @ObservedObject private var theme = ThemeManager.shared
    let token: ERC20Token
    let info: TokenBalanceInfo?
    let onTap: () -> Void // 1. 定义在这里：接收外部传入的点击动作

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: token.displayIcon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.brandAccent)
                .frame(width: 32, height: 32)
                .background(theme.brandAccent.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(token.symbol)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textPrimary)
                Text(token.name)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(info?.balance ?? "0.00") \(token.symbol)")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(theme.textPrimary)
                    .monospacedDigit()
                Text("\(info?.usdValue ?? "0.00") USD")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? theme.bgHover.opacity(0.6) : Color.clear)
        )
        .onTapGesture {
            onTap()
        }
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
    }
}
