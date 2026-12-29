import SwiftUI

struct NetworkManagementView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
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
                .zIndex(2)
            } else {
                networkListContent
                    .transition(.move(edge: .leading))
                    .zIndex(1)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
        .clipped()
    }

    private var networkListContent: some View {
        VStack(spacing: 0) {
            // 1. 顶部导航栏（紧凑高度）
            HStack {
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        isPresented = false
                    }
                }) {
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

                Text(i18n.networkTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                Button(action: {
                    editingChain = nil
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        isShowingForm = true
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 2))
                .help(i18n.networkAddCustom)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 搜索栏
            ThemedSearchField(
                placeholder: i18n.networkSearchHint,
                text: $searchText
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)

            // 3. 网络一体式分组列表（或空搜索状态）
            if filteredChains.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(theme.textSecondary.opacity(0.5))
                    Text(i18n.networkNotFound)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    AdaptiveCard(padding: 4, cornerRadius: 12) {
                        VStack(spacing: 0) {
                            ForEach(Array(filteredChains.enumerated()), id: \.element.chainId) { index, chain in
                                NetworkGroupedRow(chain: chain) {
                                    editingChain = chain
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                        isShowingForm = true
                                    }
                                }

                                if index < filteredChains.count - 1 {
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
}

// 一体式分组列表单行网络组件
private struct NetworkGroupedRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let chain: ChainConfig
    let onTap: () -> Void
    @State private var isHovered = false

    private var cleanRPCHost: String {
        URL(string: chain.rpcURL)?.host ?? chain.rpcURL
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Circle()
                    .fill(theme.brandAccent.opacity(0.14))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.brandAccent)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(chain.name)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textPrimary)

                        Text(chain.symbol)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(theme.bgElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
                            )
                    }

                    Text("Chain ID: \(chain.chainId) · \(cleanRPCHost)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? theme.bgHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

