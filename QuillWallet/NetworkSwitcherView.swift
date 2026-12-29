import SwiftUI

struct NetworkDropdownCard: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @Binding var isPresented: Bool
    var onOpenManagement: () -> Void

    @ObservedObject private var datastore = DatastoreManager.shared
    @State private var searchText: String = ""
    @State private var isManageHovered: Bool = false

    private var filteredChains: [ChainConfig] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return datastore.chains }

        return datastore.chains.filter { chain in
            chain.name.lowercased().contains(query) ||
            chain.symbol.lowercased().contains(query) ||
            String(chain.chainId).contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            
            // Title
            HStack {
                Spacer()
                Text(i18n.networkSwitcherTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.caption2)
                Spacer()
            }.padding(.top, 8)
            
            // 1. 顶部搜索框
            ThemedSearchField(
                placeholder: i18n.networkSwitcherSearchHint,
                text: $searchText
            )
            .padding(.top, 14)       // 增加顶部留白，消除贴边感
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 网络列表
            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(filteredChains, id: \.chainId) { chain in
                        NetworkDropdownRow(
                            chain: chain,
                            isSelected: chain.chainId == datastore.currentChain.chainId,
                            onSelect: {
                                selectChain(chain)
                            }
                        )
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 300)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 3. 底部快捷管理入口
            Button(action: {
                closeDropdown()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        onOpenManagement()
                    }
                }
            }) {
                HStack(spacing: 5) {
                    Text(i18n.networkSwitcherManage)
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(theme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    theme.isDark
                        ? Color.white.opacity(isManageHovered ? 0.05 : 0.02)
                        : Color.black.opacity(isManageHovered ? 0.04 : 0.015)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isManageHovered = $0 }
        }
        .frame(maxWidth: 290)
        .popoverCardStyle(cornerRadius: 12)
    }

    private func selectChain(_ chain: ChainConfig) {
        try? datastore.switchChain(to: chain.chainId)
        closeDropdown()
        server.broadcastChainChanged()
    }

    private func closeDropdown() {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            isPresented = false
        }
    }
}

private struct NetworkDropdownRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let chain: ChainConfig
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                Circle()
                    .fill(isSelected ? theme.brandAccent.opacity(0.16) : theme.bgElevated)
                    .frame(width: 26, height: 26)
                    .overlay(
                        Circle().strokeBorder(theme.borderSubtle, lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isSelected ? theme.brandAccent : theme.textSecondary)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(chain.name)
                        .font(.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Text("ID: \(chain.chainId) · \(chain.symbol)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(theme.brandAccent)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .selectableRowStyle(isSelected: isSelected, isHovered: isHovered, cornerRadius: 8)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
