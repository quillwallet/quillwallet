import SwiftUI

struct NetworkManagementView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var datastore = DatastoreManager.shared

    @State private var isShowingForm = false
    @State private var editingChain: ChainConfig? = nil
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
        ZStack {
            if isShowingForm {
                NetworkDetailView(
                    isPresented: $isShowingForm,
                    existingChain: editingChain
                )
                .transition(.move(edge: .trailing))
            } else {
                networkListContent
                    .transition(.move(edge: .leading))
            }
        }
        .clipped()
    }

    private var networkListContent: some View {
        VStack(spacing: 0) {
            // 1. 顶部导航栏
            HStack {
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        isPresented = false
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)

                Spacer()

                Text(i18n.networkTitle)
                    .font(.headline)

                Spacer()

                Button(action: {
                    editingChain = nil
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        isShowingForm = true
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .help(i18n.networkAddCustom)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 搜索栏
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundColor(.secondary)

                TextField(i18n.networkSearchHint, text: $searchText)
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
            .background(Color.secondary.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)

            // 3. 网络列表（或空搜索状态）
            if filteredChains.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(i18n.networkNotFound)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(filteredChains) { chain in
                            NetworkRowView(chain: chain) {
                                editingChain = chain
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    isShowingForm = true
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
}

// MARK: - 单行网络配置卡片

private struct NetworkRowView: View {
    let chain: ChainConfig
    let onTap: () -> Void

    private var cleanRPCHost: String {
        URL(string: chain.rpcURL)?.host ?? chain.rpcURL
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.secondary.opacity(0.1))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.caption)
                            .foregroundColor(.accentColor)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(chain.name)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)

                        Text(chain.symbol)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12))
                            .cornerRadius(4)
                    }

                    Text("Chain ID: \(chain.chainId) · \(cleanRPCHost)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

