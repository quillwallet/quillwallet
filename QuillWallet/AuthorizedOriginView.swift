import SwiftUI

struct AuthorizedOriginView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool

    @State private var showRevokeAllAlert: Bool = false

    var body: some View {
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
                Text(i18n.websiteTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Spacer()

                // 右上角：一键全部断开按钮
                if !datastore.authorizedOrigins.isEmpty {
                    Button(action: {
                        showRevokeAllAlert = true
                    }) {
                        Text(i18n.websiteRevokeAll)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(Color.red)
                    }
                    .buttonStyle(IconHoverButtonStyle(padding: 2))
                } else {
                    Text(i18n.websiteRevokeAll)
                        .font(.caption)
                        .padding(2)
                        .hidden()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 主体内容区：空状态提示 vs 一体式分组列表
            if datastore.authorizedOrigins.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "globe.badge.chevron.backward")
                        .font(.system(size: 32))
                        .foregroundStyle(theme.textSecondary.opacity(0.5))
                    Text(i18n.websiteEmpty)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textSecondary)
                    Text(i18n.websiteUsage)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
            } else {
                ScrollView(showsIndicators: false) {
                    AdaptiveCard(padding: 4, cornerRadius: 12) {
                        VStack(spacing: 0) {
                            ForEach(Array(datastore.authorizedOrigins.enumerated()), id: \.element) { index, origin in
                                ConnectedSiteGroupedRow(origin: origin) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        datastore.revokeOrigin(origin)
                                        server.broadcastAccountRevoke(origin)
                                    }
                                }

                                if index < datastore.authorizedOrigins.count - 1 {
                                    Rectangle()
                                        .fill(theme.divider)
                                        .frame(height: 1)
                                        .padding(.leading, 50)
                                        .padding(.trailing, 8)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
        .alert(i18n.websiteAlertTitle, isPresented: $showRevokeAllAlert) {
            Button(i18n.appCancel, role: .cancel) {}
            Button(i18n.websiteRevoke, role: .destructive) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    server.broadcastAccountRevoke("")
                    datastore.revokeAllOrigins()
                }
            }
        } message: {
            Text(i18n.websiteAlert)
        }
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

/// 一体式分组列表单行已授权站点（整行 hover 与右侧“断开”按钮 hover 独立）
private struct ConnectedSiteGroupedRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let origin: String
    let onRevoke: () -> Void

    @State private var isRowHovered = false
    @State private var isRevokeHovered = false

    var body: some View {
        HStack(spacing: 10) {
            // 网站安全连接图标徽章
            Circle()
                .fill(theme.brandAccent.opacity(0.14))
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: "globe")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                )

            // 域名文本
            VStack(alignment: .leading, spacing: 2) {
                Text(cleanDisplayHost(origin))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(origin)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            // 右侧独立微胶囊“断开”按钮（独立 hover 提亮）
            Button(action: onRevoke) {
                Text(I18n.shared.websiteRevoke)
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.red)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(isRevokeHovered ? 0.18 : 0.10))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { isRevokeHovered = $0 }
            .help(I18n.shared.websiteRevokeHelp)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isRowHovered ? theme.bgHover : Color.clear)
        )
        .animation(.easeOut(duration: 0.14), value: isRowHovered)
        .onHover { isRowHovered = $0 }
    }

    private func cleanDisplayHost(_ raw: String) -> String {
        if let url = URL(string: raw), let host = url.host {
            return host
        }
        return raw.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }
}

