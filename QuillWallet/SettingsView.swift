import SwiftUI

struct SettingsView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    @Binding var isPresented: Bool
    
    // switch ChangePasswordView
    @State private var showChangePassword: Bool = false
    
    // 在 SettingsView.swift 中挂载入口（极简替换）
    @State private var showConnectedSites = false
    
    // 在 SettingsView 顶部添加一个页面跳转状态
    @State private var showAddressBook: Bool = false
    
    // 在 SettingsView 中添加网络管理页面
    @State private var showNetworkManagement = false


    @AppStorage("quill_auto_lock_minutes") private var autoLockMinutes: Int = 5
    // 在 SettingsView 顶部属性区新增：
    @AppStorage("quill_block_permit2") private var blockPermit2: Bool = true
    // 全局同步切换账户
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
            } else {
                settingsContentView
                    .zIndex(1)
            }
        }
    }
    
    private var settingsContentView: some View {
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
                Text(i18n.settingTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).opacity(0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 设置内容区
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 自动锁定时间设置卡片
                    VStack(alignment: .leading, spacing: 8) {
                        Label(i18n.settingLockTimerHint, systemImage: "lock.rotation")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        Picker("", selection: $autoLockMinutes) {
                            Text(i18n.settingTimerFormat(1)).tag(1)
                            Text(i18n.settingTimerFormat(5)).tag(5)
                            Text(i18n.settingTimerFormat(15)).tag(15)
                            Text(i18n.settingTimerForever).tag(0)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: autoLockMinutes) {
                            server.resetAutoLockTimer()
                        }

                        Text(autoLockMinutes == 0 ? i18n.settingTimerWarn : i18n.settingTimerInfoFormat(autoLockMinutes))
                            .font(.caption2)
                            .foregroundColor(autoLockMinutes == 0 ? .orange : .secondary)
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    // 语言切换
                    // 语言切换设置卡片
                    VStack(alignment: .leading, spacing: 8) {
                        Label(i18n.settingLanguageHint, systemImage: "character.bubble")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        Picker("", selection: Binding(
                            get: { i18n.currentLang },
                            set: { newLang in
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    i18n.switchLang(newLang)
                                }
                            }
                        )) {
                            Text("简体中文").tag(AppLanguage.zh)
                            Text("English").tag(AppLanguage.en)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    
                    // 在 ScrollView 的 VStack 中加入高安全防御开关卡片：
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $blockPermit2) {
                            Label(i18n.settingPermit2Hint, systemImage: "shield.lefthalf.filled")
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Text(blockPermit2 ? i18n.settingPermit2Info : i18n.settingPermit2Warn)
                            .font(.caption2)
                            .foregroundColor(blockPermit2 ? .secondary : .orange)
                            .frame(maxWidth: .infinity)
                        
                        
                        Divider()
                        
                        // 账户切换在标签页全局同步.
                        Toggle(isOn: $globalAccountSync) {
                            Label(i18n.settingSyncHint, systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Text(i18n.settingSyncInfo)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    
                    // 修改锁屏密码入口卡片
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showChangePassword = true
                        }
                    }) {
                        HStack {
                            Label(i18n.settingChangePassword, systemImage: "key.horizontal.fill")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    
                    // 已连接 DApp 网站权限管理卡片
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showConnectedSites = true
                        }
                    }) {
                        HStack {
                            Label(i18n.settingWebsite, systemImage: "globe")
                                .foregroundColor(.primary)
                            Spacer()
                            Text("\(datastore.authorizedOrigins.count)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    // 联系人地址管理
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showAddressBook = true
                        }
                    }) {
                        HStack {
                            Label(i18n.settingContact, systemImage: "person.text.rectangle")
                                .foregroundColor(.primary)
                            Spacer()
                            Text("\(DatastoreManager.shared.contacts.count)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    // 在 SettingsView 的入口列表中添加：
                    Button(action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            showNetworkManagement = true
                        }
                    }) {
                        HStack(spacing: 12) {
                            Label(i18n.settingNetwork, systemImage: "point.3.connected.trianglepath.dotted")
                                .foregroundColor(.primary)
                            Spacer()
                            Text(DatastoreManager.shared.currentChain.name)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    // Quit
                    // 放在 SettingsView.swift 的 ScrollView 结束之后（或者 ScrollView 内部最下方）
                    Divider()

                    VStack(spacing: 8) {
                        // 1. 立即锁定钱包（清除内存私钥，回到解锁界面，后台 WebSocket 仍保持运行）
                        Button(action: {
                            isPresented = false
                            server.lockSession()
                        }) {
                            Label(i18n.settingLock, systemImage: "lock.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        // 2. 彻底退出 Quill Wallet 进程
                        Button(action: {
                            NSApplication.shared.terminate(nil)
                        }) {
                            Label(i18n.settingQuit, systemImage: "power")
                                .foregroundColor(.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                    .padding(.vertical, 12)

                }
                .padding(16)
            }.scrollIndicators(.hidden)
        }
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

