import SwiftUI

struct TokenManageView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool
    
    @State private var showAddTokenPage = false
    @State private var searchText: String = ""
    
    /// 根据搜索关键词实时过滤代币列表（支持 Symbol、名称或合约地址）
    private var filteredTokens: [ERC20Token] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            return datastore.getAllTokens(datastore.currentChain.chainId)
        }
        return datastore.getAllTokens(datastore.currentChain.chainId).filter { token in
            token.symbol.lowercased().contains(query) ||
            token.name.lowercased().contains(query) ||
            token.contractAddress.lowercased().contains(query)
        }
    }
    
    var body: some View {
        ZStack {
            if showAddTokenPage {
                AddCustomTokenView(isPresented: $showAddTokenPage)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
            tokenContentView.zIndex(1)
        }
    }
    
    private var tokenContentView: some View {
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
                Text(i18n.tokenManageTitle).font(.headline)
                Spacer()

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showAddTokenPage = true
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline)
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.borderless)
                .help(i18n.tokenManageAdd)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 紧凑搜索框（支持按代币符号、名称或合约地址实时过滤）
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundColor(.secondary)

                TextField(i18n.tokenManageSearchHint, text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.caption)

                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.secondary.opacity(0.08))
            .cornerRadius(8)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)

            // 3. 已添加代币控制列表（支持一键隐藏/显示）
            if filteredTokens.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundColor(.secondary.opacity(0.5))
                    Text(searchText.isEmpty ? "暂无代币" : "未找到匹配的代币")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(filteredTokens) { token in
                            TokenManageRow(token: token) { status in
                                try? datastore.setTokenHidden(token.chainId, contractAddress: token.contractAddress, hidden: status)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func toggleHidden(for token: ERC20Token) {
        try? datastore.setTokenHidden(token.chainId, contractAddress: token.contractAddress, hidden: !token.isHidden)
    }

    private func deleteToken(_ token: ERC20Token) {
        try? datastore.removeToken(token.chainId, contractAddress: token.contractAddress)
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

/// 单条代币管理行卡片（原生图标 + 右侧 Toggle 显示开关，无删除按钮）
private struct TokenManageRow: View {
    let token: ERC20Token
    let onToggleHidden: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            // 1. 直接复用 displaySystemIcon 渲染类型语义图标
            Image(systemName: token.displayIcon)
                .font(.title3)
                .foregroundColor(token.isHidden ? .secondary : .accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(Circle())

            // 2. 代币符号与合约地址（原生 ETH 显示 Native 标识）
            VStack(alignment: .leading, spacing: 2) {
                Text(token.symbol)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(token.isHidden ? .secondary : .primary)

                if token.resolvedType == .native {
                    Text("Native Asset")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    Text("\(token.contractAddress.prefix(6))...\(token.contractAddress.suffix(4))")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // 3. 右侧开关（开启 = 在主页显示，关闭 = 在主页隐藏）
            Toggle("", isOn: Binding(
                get: { !token.isHidden },
                set: { isVisible in
                    onToggleHidden(!isVisible)
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .disabled(token.type == .native)
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func iconColor(for type: TokenType) -> Color {
        switch type {
        case .native: return .indigo
        case .stable: return .green
        case .erc20:  return .accentColor
        case .erc721: return .purple
        }
    }
}

