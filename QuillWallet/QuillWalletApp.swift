import SwiftUI
import AppKit
import Combine

@main
struct QuillWalletApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // 保持你原有的 WalletWSServer 实例生命周期
    private let server = WalletWSServer()
    private var panel: NSPanel!
    private var eventMonitor: Any?
    private var lastPoppedRequestId: String?
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. 创建右上角菜单栏图标（100% 沿用你的 feather_sf 羽毛图标）
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusBarButton(hasPendingRequest: false)
        if let button = statusItem.button {
            button.action = #selector(togglePanel(_:))
            button.target = self
        }

        // 2. 配置原生 NSPopover（完整嵌入你原有的 MainPopoverContainer）
        // 2. 配置无边框、无尖角箭头的纯粹圆角浮动面板 (NSPanel)
        panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 480),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let hostingView = NSHostingView(
            rootView: MainPopoverContainer(server: server)
                .frame(width: 320, height: 480)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        )
        hostingView.safeAreaRegions = []
        panel.contentView = hostingView

        // 3. 监听点击面板外部区域时自动收起（还原原本点击外部关闭的手感）
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.panel.isVisible else { return }
            self.closePanel()
        }

        // 3. 监听 currentPendingRequest 变化：动态更新“新请求”标签，并主动弹出窗口！
        server.onRequestUpdate = { [weak self] in
            guard let self = self else { return }
            let hasReq = (self.server.currentPendingRequest != nil)
            self.updateStatusBarButton(hasPendingRequest: hasReq)
            if hasReq {
                self.showPanel()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: Notification.Name("CloseWalletPanel"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closePanel()
            }
        }
        
        // update lock state
        observeLockState()
        
        // USB 断开，立刻锁屏
        NotificationCenter.default.addObserver(
            forName: .usbDeviceDidUnmount,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let server = self?.server else { return }
            Task { @MainActor in
                guard KeystoreManager.shared.isUSBMode else { return }
                
                // 1. 切回本地模式
                KeystoreManager.shared.initLocalMode()
                
                // 2. 立刻锁屏
                server.lockSession()
            }
        }
    }
    
    private func observeLockState() {
        server.$isUnlocked
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isUnlocked in
                self?.updateMenuBarIcon(isUnlocked: isUnlocked)
            }
            .store(in: &cancellables)
    }
    
    private func updateMenuBarIcon(isUnlocked: Bool) {
        statusItem?.button?.alphaValue = isUnlocked ? 1.0 : 0.45
    }

    /// 同步保留你原有的图标与“新请求”动态文字提示
    private func updateStatusBarButton(hasPendingRequest: Bool) {
        guard let button = statusItem.button else { return }
        if let image = NSImage(named: "feather1") {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            button.image = image
        }
        if hasPendingRequest {
            //button.title = " 新请求"
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
        }
    }
    
    @objc private func togglePanel(_ sender: AnyObject?) {
        if panel.isVisible {
            closePanel()
        } else {
            showPanel()
        }
    }

    func showPanel() {
        guard let button = statusItem.button, let buttonWindow = button.window else { return }
        // 精准计算菜单栏图标正下方居中的坐标（紧贴菜单栏下方 6pt，无箭头）
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let panelWidth: CGFloat = 320
        let panelHeight: CGFloat = 480
        
        // 1. 水平方向：居中对齐羽毛图标，且右侧距离屏幕边缘至少留 8pt 防越界
        let screenMaxX = screen?.visibleFrame.maxX ?? (buttonFrame.midX + panelWidth / 2)
        let x = min(buttonFrame.maxX - buttonFrame.width, screenMaxX - panelWidth - 8)

        // 2. 垂直方向：screen.visibleFrame.maxY 精确等于系统菜单栏的最下边缘，再往下留 6pt 间距
        let menuBarBottomY = screen?.visibleFrame.maxY ?? buttonFrame.minY
        let y = menuBarBottomY - panelHeight - 0
        
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.layoutIfNeeded() // 关键：强制 SwiftUI 在窗口可见前先完成新页面绘制，彻底杜绝旧帧残留
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func closePanel() {
        panel.orderOut(nil)
    }
}

// 原有 MainPopoverContainer 100% 保持原封不动
struct MainPopoverContainer: View {
    @ObservedObject var server: WalletWSServer

    var body: some View {
        Group {
            if !server.isUnlocked {
                // 第一道门：未解锁时，无论看资产还是有新交易请求，都先进入解锁页面
                UnlockWalletView(server: server)
            } else if let req = server.currentPendingRequest {
                // 第二道门：已解锁且有网页请求 -> 弹出交易对话气泡（此时可直接点击确认，无需再按指纹）
                SignerPopoverView(server: server, request: req)
            } else {
                // 第三道门：已解锁且无请求 -> 正常显示账户资产主页
                HomeWalletView(server: server)
            }
        }
        // 关键修改：使用系统级自适应实色背景，彻底隔绝底层网页颜色干扰
        .background(Color(nsColor: .textBackgroundColor))
        .animation(.easeInOut(duration: 0.2), value: server.isUnlocked)
    }
}

