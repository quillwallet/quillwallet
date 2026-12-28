import SwiftUI

struct NetworkDropdownCard: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @Binding var isPresented: Bool
    var onOpenManagement: () -> Void

    @ObservedObject private var datastore = DatastoreManager.shared
    @State private var searchText: String = ""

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
            // 1. 顶部搜索框（完全对齐 NetworkManagementView 搜索栏样式）
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                TextField(i18n.networkSwitcherSearchHint, text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.caption)

                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.1))
            .cornerRadius(8)
            .padding(10)

            Divider()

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

            Divider()

            // 3. 底部快捷管理入口（与列表样式统一）
            Button(action: {
                closeDropdown()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        onOpenManagement()
                    }
                }
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.caption2)
                    Text(i18n.networkSwitcherManage)
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .foregroundColor(.accentColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Color.secondary.opacity(0.04))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: 290)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 6)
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
    let chain: ChainConfig
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                Circle()
                    .fill(isSelected ? Color.green.opacity(0.15) : Color.secondary.opacity(0.1))
                    .frame(width: 26, height: 26)
                    .overlay(
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 10))
                            .foregroundColor(isSelected ? .green : .secondary)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(chain.name)
                        .font(.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text("ID: \(chain.chainId) · \(chain.symbol)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(isSelected ? Color.secondary.opacity(0.08) : Color.clear)
            .cornerRadius(8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

