import SwiftUI

struct TokenManageView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool

    @State private var showAddTokenPage = false
    @State private var searchText: String = ""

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
            // 底层列表常驻，从添加代币页返回时保留滚动位置
            tokenContentView
                .zIndex(1)

            if showAddTokenPage {
                AddCustomTokenView(isPresented: $showAddTokenPage)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }

    private var tokenContentView: some View {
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
                Text(i18n.tokenManageTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Spacer()

                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showAddTokenPage = true
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 2))
                .help(i18n.tokenManageAdd)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 紧凑搜索框
            ThemedSearchField(
                placeholder: i18n.tokenManageSearchHint,
                text: $searchText
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)

            // 3. 一体式分组代币列表
            if filteredTokens.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(theme.textSecondary.opacity(0.5))
                    Text(searchText.isEmpty ? "暂无代币" : "未找到匹配的代币")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    AdaptiveCard(padding: 4, cornerRadius: 12) {
                        VStack(spacing: 0) {
                            ForEach(Array(filteredTokens.enumerated()), id: \.element.id) { index, token in
                                TokenGroupedRow(token: token) { status in
                                    try? datastore.setTokenHidden(
                                        token.chainId,
                                        contractAddress: token.contractAddress,
                                        hidden: status
                                    )
                                }

                                if index < filteredTokens.count - 1 {
                                    Rectangle()
                                        .fill(theme.divider)
                                        .frame(height: 1)
                                        .padding(.leading, 52)
                                        .padding(.trailing, 8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

/// 一体式分组列表单行代币组件
private struct TokenGroupedRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let token: ERC20Token
    let onToggleHidden: (Bool) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            // 1. 类型语义图标（隐藏时自动弱化底色与前景色）
            Image(systemName: token.displayIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(token.isHidden ? theme.textSecondary : theme.brandAccent)
                .frame(width: 30, height: 30)
                .background(token.isHidden ? theme.bgElevated : theme.brandAccent.opacity(0.14))
                .clipShape(Circle())

            // 2. 代币符号与合约地址
            VStack(alignment: .leading, spacing: 2) {
                Text(token.symbol)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(token.isHidden ? theme.textSecondary : theme.textPrimary)

                if token.resolvedType == .native {
                    Text("Native Asset")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                } else {
                    Text("\(token.contractAddress.prefix(6))...\(token.contractAddress.suffix(4))")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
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
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? theme.bgHover : Color.clear)
        )
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

