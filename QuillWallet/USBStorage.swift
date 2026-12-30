import AppKit
import Combine

final class USBStorageMonitor: ObservableObject {
    static let shared = USBStorageMonitor()
    
    /// 当前追踪的第一个可用 USB 卷挂载路径（例如 file:///Volumes/MyUSB/）
    @Published private(set) var usbVolumeURL: URL? = nil
    
    /// 是否存在可用的 USB 存储设备（供 Unlock 页面控制开关显隐）
    var isUSBAvailable: Bool {
        usbVolumeURL != nil
    }
    
    private init() {
        scanFirstAvailableUSB()
        registerNotifications()
    }
    
    private func registerNotifications() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self,
            selector: #selector(handleMount(_:)),
            name: NSWorkspace.didMountNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleUnmount(_:)),
            name: NSWorkspace.didUnmountNotification,
            object: nil
        )
    }
    
    /// 应用启动时扫描已连接的 USB 设备，取第一个可用设备
    private func scanFirstAvailableUSB() {
        let keys: [URLResourceKey] = [
            .volumeIsRemovableKey,
            .volumeIsEjectableKey,
            .volumeIsLocalKey,
            .volumeIsReadOnlyKey
        ]
        
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) else { return }
        
        self.usbVolumeURL = urls.first { isValidUSB(url: $0) }
    }
    
    @objc private func handleMount(_ notification: Notification) {
        // 只关注第一个可用设备，已有设备时忽略后续插入
        guard usbVolumeURL == nil,
              let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
              isValidUSB(url: url) else { return }
        
        DispatchQueue.main.async {
            self.usbVolumeURL = url
        }
    }
    
    @objc private func handleUnmount(_ notification: Notification) {
        guard let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
              url == usbVolumeURL else { return }
        
        DispatchQueue.main.async {
            self.usbVolumeURL = nil
            // 仅向外广播设备已断开通知，由业务层自行订阅处理（结束 USB 模式、锁定、回锁屏等）
            NotificationCenter.default.post(name: .usbDeviceDidUnmount, object: url)
        }
    }
    
    /// 过滤出可写的外接物理存储卷（排除内置硬盘、网络共享盘、只读 .dmg 镜像）
    private func isValidUSB(url: URL) -> Bool {
        let keys: Set<URLResourceKey> = [
            .volumeIsRemovableKey,
            .volumeIsEjectableKey,
            .volumeIsLocalKey,
            .volumeIsReadOnlyKey
        ]
        
        guard let values = try? url.resourceValues(forKeys: keys),
              values.volumeIsLocal == true,
              values.volumeIsReadOnly == false,
              (values.volumeIsRemovable == true || values.volumeIsEjectable == true) else {
            return false
        }
        
        return true
    }
}

extension Notification.Name {
    /// 追踪的 USB 存储设备已被推出或拔出时触发（主线程派发）
    static let usbDeviceDidUnmount = Notification.Name("QuillWallet.usbDeviceDidUnmount")
}

