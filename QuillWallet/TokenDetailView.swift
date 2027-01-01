import SwiftUI

struct TokenDetailView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    
    let token: ERC20Token
    @Binding var isPresented: Bool
    
    // go to send page
    @State private var showSendPage: Bool = false
    
    // copy action
    @State private var isAddressCopied: Bool = false
    @State private var isContractCopied: Bool = false
    
    
    private var isNativeToken: Bool {
        token.resolvedType == .native
    }
    
    private var balanceInfo : TokenBalanceInfo? {
        let currentBalanceMap = datastore.getTokenBalanceMap(token.chainId, accountAddress: server.walletAddress)
        return currentBalanceMap[token.contractAddress.lowercased()]
    }
    
    var body: some View {
        ZStack {
            // 预选当前代币的定向转账页
            if showSendPage {
                SendTransferView(
                    server: server, isPresented: $showSendPage, initialToken: token
                )
                .transition(.move(edge: .trailing))
                .zIndex(2)
            }
            
            // 底层详情页常驻，从转账页返回时保持滚动状态
            detailContentView.zIndex(1)
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }
    
    private var detailContentView: some View {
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
                
                Circle()
                    .fill(theme.brandAccent.opacity(0.14))
                    .frame(width: 18, height: 18)
                    .overlay(
                        Image(systemName: token.displayIcon)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.brandAccent)
                    )
                               
                Text(token.name)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                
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
            
            // 2. 主体滚动区
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    heroBalanceCard
                    metadataGroupCard
                    
                    if let explorerURL = buildExplorerURL() {
                        explorerLinkButton(url: explorerURL)
                    }
                }
                .padding(16)
            }
        }
    }
    
    // - 卡片一：核心余额与操作按钮卡片
    private var heroBalanceCard: some View {
        AdaptiveCard(padding: 16, cornerRadius: 12) {
            VStack(spacing: 14) {
                // 代币图标圆徽章
                // 可用余额数字 + 符号
                VStack(spacing: 4) {
                    Text("\(balanceInfo?.balance ?? "0.00" ) \(token.symbol)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    
                    Text("\(balanceInfo?.usdValue ?? "0.00") USD")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                        .monospacedDigit()
                    
                }
                
                // 并排主次双按钮：Send（定向发送） + Receive（复制当前收款地址）
                HStack(spacing: 10) {
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showSendPage = true
                        }
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                            Text(i18n.tokenDetailSend)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
                    
                    Button(action: copyWalletAddress) {
                        HStack(spacing: 5) {
                            Image(systemName: isAddressCopied ? "checkmark" : "arrow.down.left")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isAddressCopied ? Color.green : theme.textPrimary)
                            Text(
                                isAddressCopied ? i18n.appCopied : i18n.tokenDetailReceive
                            )
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(isAddressCopied ? Color.green : theme.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                    }
                    .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 9))
                }
            }
        }
    }
    
    // - 卡片二：链上属性与合约信息卡片
    private var metadataGroupCard: some View {
        AdaptiveCard(padding: 0, cornerRadius: 12) {
            VStack(spacing: 0) {
                // 1. 所属网络
                HStack {
                    Text(i18n.tokenDetailNetwork)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(datastore.currentChain.name)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(12)

                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
                    .padding(.horizontal, 12)

                // 2. 资产标准类型
                HStack {
                    Text(i18n.tokenDetailType)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(isNativeToken ? "Native Asset" : (token.type == .erc721 ? "ERC-721" : "ERC-20"))
                        .font(.system(.caption, design: .monospaced))
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(12)

                // 3. 合约地址（仅非原生代币显示，支持整行一键复制）
                if !isNativeToken {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                        .padding(.horizontal, 12)

                    Button(action: copyContractAddress) {
                        HStack {
                            Text(i18n.tokenDetailContract)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Text("\(token.contractAddress.prefix(8))...\(token.contractAddress.suffix(8))")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(isContractCopied ? Color.green : theme.textPrimary)

                                Image(systemName: isContractCopied ? "checkmark" : "doc.on.doc")
                                    .font(.caption2)
                                    .foregroundStyle(isContractCopied ? Color.green : theme.textSecondary)
                            }
                        }
                        .padding(12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(token.contractAddress)
                }

                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
                    .padding(.horizontal, 12)

                // 4. 小数精度 (Decimals)
                HStack {
                    Text(i18n.tokenDetailDecimals)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text("\(token.decimals)")
                        .font(.system(.caption, design: .monospaced))
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(12)
            }
        }
    }

    // - 底部：区块浏览器快捷跳转按钮
    private func explorerLinkButton(url: URL) -> some View {
        Button(action: {
            NSWorkspace.shared.open(url)
        }) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.forward.square")
                    .font(.caption)
                Text(i18n.tokenDetailExplorer)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 10))
    }

    // 辅助方法

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func copyWalletAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(server.walletAddress, forType: .string)
        withAnimation { isAddressCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isAddressCopied = false }
        }
    }

    private func copyContractAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(token.contractAddress, forType: .string)
        withAnimation { isContractCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isContractCopied = false }
        }
    }

    private func buildExplorerURL() -> URL? {
        let baseURL: String? = {
            switch token.chainId {
            case 1:        return "https://etherscan.io"
            case 11155111: return "https://etherscan.io"
            case 42161:    return "https://arbiscan.io"
            case 10:       return "https://etherscan.io"
            case 8453:     return "https://basescan.org"
            case 137:      return "https://polygonscan.com"
            case 56:       return "https://bscscan.com"
            default:       return nil
            }
        }()

        guard let base = baseURL else { return nil }
        if isNativeToken {
            return URL(string: "\(base)/address/\(server.walletAddress)")
        } else {
            return URL(string: "\(base)/token/\(token.contractAddress)?a=\(server.walletAddress)")
        }
    }
}

