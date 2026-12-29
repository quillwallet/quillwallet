import SwiftUI

struct SettingsView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool

    @State private var showChangePassword: Bool = false
    @State private var showConnectedSites = false
    @State private var showAddressBook: Bool = false
    @State private var showNetworkManagement = false

    @AppStorage("quill_auto_lock_minutes") private var autoLockMinutes: Int = 5
    @AppStorage("quill_block_permit2") private var blockPermit2: Bool = true
    @AppStorage("quill_global_account_sync") private var globalAccountSync: Bool = true

    var body: some View {
        ZStack {
            if showChangePassword {
                ChangePasswordView(isPresented: $showChangePassword)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showConnectedSites {
                AuthorizedOriginView(server: server, isPresented: $showConnectedSites)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showAddressBook {
                AddressBookView(selectedAddress: .constant(""), isPresented: $showAddressBook, isPickerMode: false)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            } else if showNetworkManagement {
                NetworkManagementView(isPresented: $showNetworkManagement)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
            
            // 设置主页始终保持存活，滚动位置永远不会丢失
            settingsContentView.zIndex(1)
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }

    private var settingsContentView: some View {
        VStack(spacing: 0) {
            // 1. 统一二级页面顶部导航栏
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
                Text(i18n.settingTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text(i18n.appNavBack)
                    .opacity(0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 设置内容区
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 自动锁定时间设置卡片
                    AdaptiveCard(padding: 12, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(i18n.settingLockTimerHint, systemImage: "lock.rotation")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.textSecondary)

                            ThemedSegmentedPicker(
                                options: [
                                    (i18n.settingTimerFormat(1), 1),
                                    (i18n.settingTimerFormat(5), 5),
                                    (i18n.settingTimerFormat(15), 15),
                                    (i18n.settingTimerForever, 0)
                                ],
                                selection: $autoLockMinutes
                            )
                            .onChange(of: autoLockMinutes) {
                                server.resetAutoLockTimer()
                            }

                            Text(autoLockMinutes == 0 ? i18n.settingTimerWarn : i18n.settingTimerInfoFormat(autoLockMinutes))
                                .font(.caption2)
                                .foregroundStyle(autoLockMinutes == 0 ? Color.orange : theme.textSecondary)
                        }
                    }

                    // 新增：外观主题切换卡片（跟随系统 / 浅色 / 深色）
                    AdaptiveCard(padding: 12, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(i18n.settingThemeHint, systemImage: "circle.lefthalf.filled")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.textSecondary)

                            ThemedSegmentedPicker(
                                options: [
                                    (i18n.settingThemeSystem, AppThemeMode.system),
                                    (i18n.settingThemeLight, AppThemeMode.light),
                                    (i18n.settingThemeDark, AppThemeMode.dark),
                                    (i18n.settingThemeAccent, AppThemeMode.accent),
                                ],
                                selection: Binding(
                                    get: { theme.currentMode },
                                    set: { theme.switchTheme($0) }
                                )
                            )
                        }
                    }

                // 语言切换设置卡片
                AdaptiveCard(padding: 12, cornerRadius: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(i18n.settingLanguageHint, systemImage: "character.bubble")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textSecondary)

                        ThemedSegmentedPicker(
                            options: [
                                ("简体中文", AppLanguage.zh),
                                ("English", AppLanguage.en)
                            ],
                            selection: Binding(
                                get: { i18n.currentLang },
                                set: { i18n.switchLang($0) }
                            )
                        )
                    }
                }
                    
                    // 高安全防御开关卡片
                    AdaptiveCard(padding: 12, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(isOn: $blockPermit2) {
                                    Label(i18n.settingPermit2Hint, systemImage: "shield.lefthalf.filled")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                }
                                .toggleStyle(.switch)
                                .controlSize(.small)

                                Text(blockPermit2 ? i18n.settingPermit2Info : i18n.settingPermit2Warn)
                                    .font(.caption2)
                                    .foregroundStyle(blockPermit2 ? theme.textSecondary : Color.orange)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Rectangle()
                                .fill(theme.divider)
                                .frame(height: 1)

                            // 账户切换全局同步
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(isOn: $globalAccountSync) {
                                    Label(i18n.settingSyncHint, systemImage: "arrow.triangle.2.circlepath")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                }
                                .toggleStyle(.switch)
                                .controlSize(.small)

                                Text(i18n.settingSyncInfo)
                                    .font(.caption2)
                                    .foregroundStyle(theme.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    
                    VStack(spacing: 8) {
                        // 修改锁屏密码入口卡片
                        Button(action: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showChangePassword = true
                            }
                        }) {
                            AdaptiveCard(padding: 12, cornerRadius: 8) {
                                HStack {
                                    Label(i18n.settingChangePassword, systemImage: "key.horizontal.fill")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        // 已连接 DApp 网站权限管理卡片
                        Button(action: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showConnectedSites = true
                            }
                        }) {
                            AdaptiveCard(padding: 12, cornerRadius: 8) {
                                HStack {
                                    Label(i18n.settingWebsite, systemImage: "globe")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Text("\(datastore.authorizedOrigins.count)")
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        // 联系人地址管理
                        Button(action: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showAddressBook = true
                            }
                        }) {
                            AdaptiveCard(padding: 12, cornerRadius: 8) {
                                HStack {
                                    Label(i18n.settingContact, systemImage: "person.text.rectangle")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Text("\(DatastoreManager.shared.contacts.count)")
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        
                        // 网络管理入口
                        Button(action: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                showNetworkManagement = true
                            }
                        }) {
                            AdaptiveCard(padding: 12, cornerRadius: 8) {
                                HStack(spacing: 12) {
                                    Label(i18n.settingNetwork, systemImage: "point.3.connected.trianglepath.dotted")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Text(DatastoreManager.shared.currentChain.name)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                        .padding(.vertical, 4)

                    // 底部锁定与退出按钮（使用自定义 SecondaryPillButtonStyle 消除系统 .bordered 灰蒙感）
                    VStack(spacing: 10) {
                        Button(action: {
                            isPresented = false
                            server.lockSession()
                        }) {
                            Label(i18n.settingLock, systemImage: "lock.fill")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 10))

                        Button(action: {
                            NSApplication.shared.terminate(nil)
                        }) {
                            Label(i18n.settingQuit, systemImage: "power")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(Color.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 10))
                    }
                    .padding(.bottom, 12)
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

