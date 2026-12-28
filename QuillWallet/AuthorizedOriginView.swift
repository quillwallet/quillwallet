import SwiftUI

struct AuthorizedOriginView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool

    @State private var showRevokeAllAlert: Bool = false

    var body: some View {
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
                Text(i18n.websiteTitle).font(.headline)
                Spacer()

                // 右上角：一键全部断开按钮（仅当存在已授权网站时显示）
                if !datastore.authorizedOrigins.isEmpty {
                    Button(i18n.websiteRevokeAll) {
                        showRevokeAllAlert = true
                    }
                    .font(.caption)
                    .foregroundColor(.red)
                    .buttonStyle(.borderless)
                } else {
                    // 占位保持标题居中对齐
                    Text(i18n.websiteRevokeAll).font(.caption).hidden()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 主体内容区：空状态提示 vs 已授权站点卡片列表
            if datastore.authorizedOrigins.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "globe.badge.chevron.backward")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(i18n.websiteEmpty)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)
                    Text(i18n.websiteUsage)
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(datastore.authorizedOrigins, id: \.self) { origin in
                            ConnectedSiteRow(origin: origin) {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    datastore.revokeOrigin(origin)
                                    server.broadcastAccountRevoke(origin)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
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

/// 单条已授权网站卡片
private struct ConnectedSiteRow: View {
    let origin: String
    let onRevoke: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            // 网站安全连接图标徽章
            Circle()
                .fill(Color.green.opacity(0.12))
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: "globe")
                        .font(.caption)
                        .foregroundColor(.green)
                )

            // 域名文本
            VStack(alignment: .leading, spacing: 2) {
                Text(cleanDisplayHost(origin))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(origin)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // 右侧独立微胶囊“断开”按钮
            Button(action: onRevoke) {
                Text(I18n.shared.websiteRevoke)
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundColor(.red)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(I18n.shared.websiteRevokeHelp)
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    /// 提取干净的主域名用于主标题展示（如 https://uniswap.org -> app.uniswap.org）
    private func cleanDisplayHost(_ raw: String) -> String {
        if let url = URL(string: raw), let host = url.host {
            return host
        }
        return raw.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }
}

