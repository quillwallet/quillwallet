import SwiftUI

struct SettingsView: View {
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
                        Text("返回")
                    }
                }
                .buttonStyle(.borderless)

                Spacer()
                Text("安全与设置").font(.headline)
                Spacer()
                Text("返回").opacity(0)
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
                        Label("自动锁定时间", systemImage: "lock.rotation")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        Picker("", selection: $autoLockMinutes) {
                            Text("1 分钟").tag(1)
                            Text("5 分钟").tag(5)
                            Text("15 分钟").tag(15)
                            Text("永不").tag(0)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: autoLockMinutes) {
                            server.resetAutoLockTimer()
                        }

                        Text(autoLockMinutes == 0 ? "警告：仅在手动点击锁定时才会清除内存私钥" : "无操作 \(autoLockMinutes) 分钟后自动清除内存私钥并上锁")
                            .font(.caption2)
                            .foregroundColor(autoLockMinutes == 0 ? .orange : .secondary)
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    // 在 ScrollView 的 VStack 中加入高安全防御开关卡片：
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $blockPermit2) {
                            Label("拦截 Permit2 离线授权", systemImage: "shield.lefthalf.filled")
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Text(blockPermit2
                             ? "已开启：自动屏蔽 ERC-20 Permit2 离线签名，强制 DApp 降级为安全的链上 Approve 交易。"
                             : "警告：已关闭拦截，允许 DApp 请求免 Gas 离线代币授权，请务必仔细核对签名参数。")
                            .font(.caption2)
                            .foregroundColor(blockPermit2 ? .secondary : .orange)
                            .frame(maxWidth: .infinity)
                        
                        
                        Divider()
                        
                        // 账户切换在标签页全局同步.
                        Toggle(isOn: $globalAccountSync) {
                            Label("账户切换时标签页全局同步", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Text("默认仅同步当前标签页，后台网页保持原状以保护隐私")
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
                            Label("修改锁屏密码", systemImage: "key.horizontal.fill")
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
                            Label("已连接网站", systemImage: "globe")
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
                            Label("常用地址簿", systemImage: "person.text.rectangle")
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
                            Label("网络管理", systemImage: "point.3.connected.trianglepath.dotted")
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
                            Label("立即锁定钱包", systemImage: "lock.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        // 2. 彻底退出 Quill Wallet 进程
                        Button(action: {
                            NSApplication.shared.terminate(nil)
                        }) {
                            Label("退出 Quill", systemImage: "power")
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

