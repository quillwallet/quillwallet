import Foundation
import Network
import SwiftUI

struct PendingSignRequest: Identifiable {
    let id: Int
    let origin: String
    let method: String
    let rawParams: String
    let connection: NWConnection?
}

@MainActor
class WalletWSServer: ObservableObject {
    /// 统一代理当前激活网络配置（单一数据源，无需手动赋值同步）
    var currentChain: ChainConfig {
        DatastoreManager.shared.currentChain
    }
    
    /// 当前链的十六进制 ID（供 eth_chainId 与 chainChanged 事件直接返回，如 "0x1" / "0x2105"）
    var currentChainIdHex: String {
        "0x" + String(currentChain.chainId, radix: 16)
    }
    
    var onRequestUpdate: (() -> Void)?
    
    // 0. 当前的WS连接
    private var activeConnections: [NWConnection] = []
   
    // 1. 将 unlockedPrivateKey 改为计算属性：每次访问时才临时解密 data.bin 提取私钥，不常驻内存
    var unlockedPrivateKey: String? {
        guard isUnlocked,
              let currentAddr = KeystoreManager.shared.currentAccount?.address else {
            return nil
        }
        return try? KeystoreManager.shared.fetchPrivateKey(forAddress: currentAddr)
    }

    // 2. 顺便把 walletAddress 也统一代理到 KeystoreManager（确保启动解锁或切换账户后全局地址永远同步）
    var walletAddress: String {
        KeystoreManager.shared.currentAccount?.address ?? "0x71C7656EC7ab88b098defB751B7401B5f6d8976F"
    }
    
    var currentAccount: PublicAccountInfo? {
        return KeystoreManager.shared.currentAccount
    }
    
    // 替换 WalletWSServer 中原有的 walletAddress 定义：
    @Published var hasImportedKey: Bool = UserDefaults.standard.bool(forKey: "has_imported_key")

    // 解锁后临时驻留内存的私钥（锁定或退出时自动清零）
    var authorizedOrigins: [String] {
        return DatastoreManager.shared.authorizedOrigins
    }
    
    // 在 WalletWSServer 中替换原有的 authorizedOrigins 属性与操作：
    func isOriginAuthorized(_ origin: String) -> Bool {
        return DatastoreManager.shared.isOriginAuthorized(origin)
    }

    func addAuthorizedOrigin(_ origin: String) {
        DatastoreManager.shared.authorizeOrigin(origin)
    }

    var shortAddress: String {
        "\(walletAddress.prefix(6))...\(walletAddress.suffix(4))"
    }
    
    // 1. 将单变量替换为请求队列（只增不减，直到用户明确点击确认或拒绝）
    @Published var requestQueue: [PendingSignRequest] = []
    @Published var statusText: String = "监听端口 127.0.0.1:8546"

    private var listener: NWListener?
    private let allowedOriginPrefix = "chrome-extension://"

    // 在 WalletWSServer 类中添加以下属性：
    @Published var isUnlocked: Bool = false
    private var autoLockWorkItem: DispatchWorkItem?
    private var autoLockTimeout: TimeInterval = 3 * 60 // 3分钟无操作自动上锁
    
    init() {
        startServer()
    }
    
    // 计算属性：永远取队列里的第一条待处理消息
    var currentPendingRequest: PendingSignRequest? {
        requestQueue.first
    }
    
    // 解锁成功后调用，并重置自动上锁倒计时
    func unlockSession() {
        isUnlocked = true
        resetAutoLockTimer()
    
        // clear memory
        KeystoreManager.shared.lock()
    }

    func lockSession() {
        isUnlocked = false
        autoLockWorkItem?.cancel()
    }

    func resetAutoLockTimer() {
        autoLockWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.lockSession()
        }
        let minutes = UserDefaults.standard.object(forKey: "quill_auto_lock_minutes") as? Int ?? 5
        autoLockTimeout = TimeInterval(minutes * 60)
        
        // 如果用户选了“永不 (0)”，则不启动自动锁定倒计时
        guard minutes > 0 else { return }
        autoLockWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + autoLockTimeout, execute: workItem)
    }
    

    func startServer() {
        let parameters = NWParameters.tcp
        // 1. 显式指定本地回环地址与端口
        if let port = NWEndpoint.Port(rawValue: 8546) {
            parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
        }

        // 2. 修正后的 NWProtocolWebSocket 握手校验写法（适配 Xcode 15.4）
        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        wsOptions.setClientRequestHandler(DispatchQueue.main) { [weak self] _, headers in
            guard let self = self else {
                return NWProtocolWebSocket.Response(status: .reject, subprotocol: nil, additionalHeaders: nil)
            }
            let origin = headers.first(where: { $0.name.lowercased() == "origin" })?.value ?? ""
            if origin.hasPrefix(self.allowedOriginPrefix) {
                return NWProtocolWebSocket.Response(status: .accept, subprotocol: nil, additionalHeaders: nil)
            } else {
                print("拦截非法连接来源: \(origin)")
                return NWProtocolWebSocket.Response(status: .reject, subprotocol: nil, additionalHeaders: nil)
            }
        }
        parameters.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)

        do {
            listener = try NWListener(using: parameters)
            listener?.newConnectionHandler = { [weak self] connection in
                // 使用 nonisolated 闭包安全桥接到 MainActor
                DispatchQueue.main.async { [weak self] in
                    self?.handleConnection(connection)
                }
            }
            listener?.start(queue: .main)
        } catch {
            statusText = "端口启动失败: \(error.localizedDescription)"
        }
    }

    private func handleConnection(_ connection: NWConnection) {
        activeConnections.append(connection)
            connection.stateUpdateHandler = { [weak self] state in
            if case .cancelled = state {
                DispatchQueue.main.async { [weak self] in
                    self?.activeConnections.removeAll { $0 === connection }
                }
            } else if case .failed = state {
                DispatchQueue.main.async { [weak self] in
                    self?.activeConnections.removeAll { $0 === connection }
                }
            }
        }
        connection.start(queue: .main)
        receiveNextMessage(on: connection)
    }
    
    /// 向指定已撤销授权的网站定向广播账号清空事件（accountsChanged: []）
    func broadcastAccountRevoke(_ origin: String) {
        let cleanOrigin = origin.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetOrigins: [String] = cleanOrigin.isEmpty ? authorizedOrigins : [cleanOrigin]
        broadcastPayload([
            "eventName": "accountsChanged",
            "eventData": [],
            "authorizedOrigins":  targetOrigins,
            "globalSync": true,
        ])
    }
    
    /// 主动向浏览器插件推送账户切换事件（附带是否开启全局同步的偏好设置）
    func broadcastAccountsChanged(newAddress: String) {
        let globalSync = UserDefaults.standard.bool(forKey: "quill_global_account_sync")
        let payload: [String: Any] = [
            "eventName": "accountsChanged",
            "eventData": newAddress.isEmpty ? [] : [newAddress],
            // 设置是否只通知当前活跃标签页
            "globalSync": globalSync,
            // 白名单，因为浏览器不知道哪些已经被取消了授权.
            "authorizedOrigins": authorizedOrigins
        ]
        broadcastPayload(payload)
    }
    
    // switch chain and broadcast
    func switchChain(chainId: Int) {
        try? DatastoreManager.shared.switchChain(to: chainId)
        broadcastChainChanged()
    }
 
    /// 向所有已连接的 DApp 广播 EIP-1193 chainChanged 事件
    func broadcastChainChanged() {
        let hexId = currentChainIdHex
        let payload: [String: Any] = [
            "eventName": "chainChanged",
            "eventData": hexId,
            "authorizedOrigins": authorizedOrigins,
            "globalSync": true,
        ]
        broadcastPayload(payload)
    }
    
    private func broadcastPayload(_ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        let wsMetadata = NWProtocolWebSocket.Metadata(opcode: .text)
        
        let context = NWConnection.ContentContext(identifier: "wsEvent", metadata: [wsMetadata])
        for conn in activeConnections where conn.state == .ready {
            conn.send(content: data, contentContext: context, isComplete: true, completion: .idempotent)
        }
    }

    private func receiveNextMessage(on connection: NWConnection) {
        connection.receiveMessage { [weak self] content, _, _, error in
            if let data = content, !data.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    self?.processRPCMessage(data: data, connection: connection)
                }
            }
            if error == nil {
                DispatchQueue.main.async { [weak self] in
                    self?.receiveNextMessage(on: connection)
                }
            }
        }
    }

    private func processRPCMessage(data: Data, connection: NWConnection) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? Int,
              let method = json["method"] as? String else { return }

        let origin = json["origin"] as? String ?? "未知 DApp"

        // 第一层：完全公开的环境查询（无论是否解锁，均后台静默返回）
        if method == "eth_chainId" {
            sendResponse(id: id, result: self.currentChainIdHex, error: nil, to: connection)
            return
        }
        
        // 兼容旧的协议
        if method == "net_version" {
            sendResponse(id: id, result: String(currentChain.chainId), error: nil, to: connection)
            return
        }
        
        // 静默返回客户端版本信息（Uniswap / wagmi 切换账户时的标准只读指纹查询）
        if method == "web3_clientVersion" {
            sendResponse(id: id, result: "QuillWallet/1.0.0", error: nil, to: connection)
            return
        }
        
        // permission revoke
        if method == "wallet_revokePermissions" || method == "removePermissions" {
            // 1. 若为标准 EIP-2255 wallet_revokePermissions，校验 params[0] 字典结构
            if method == "wallet_revokePermissions" {
                guard let params = json["params"] as? [[String: Any]],
                      let permissions = params.first,
                      permissions["eth_accounts"] != nil else {
                    sendResponse(id: id, result: nil, error: ["code": -32602, "message": "Invalid permissions parameter"], to: connection)
                    return
                }
            }

            // 2. 获取当前连接的 origin，从本地已授权列表中移除并保存
            let targetOrigin = origin
            DispatchQueue.main.async {
                if !targetOrigin.isEmpty {
                    DatastoreManager.shared.revokeOrigin(targetOrigin) // 替换为你移除授权域名的方法
                }

                // 3. 返回标准 null 响应
                self.sendResponse(id: id, result: NSNull(), error: nil, to: connection)

                // 4. 向该连接广播 accountsChanged: []，通知 DApp 断开连接状态
                self.broadcastAccountRevoke(origin)
            }
            return
        }
        
        // 执行网络切换.
        if method == "wallet_switchEthereumChain" {
            // 1. 严格校验网站是否已授权，拦截未授权网页的静默切链请求
            guard isOriginAuthorized(origin) else { // 替换为你的连接来源授权校验方法
                sendResponse(id: id, result: nil, error: ["code": 4100, "message": "Unauthorized: Please connect wallet first."], to: connection)
                return
            }
            
            // 2. 参数校验
            guard let params = json["params"] as? [[String: Any]],
                      let rawHex = (params.first?["chainId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                      rawHex.hasPrefix("0x"),
                      let targetChainId = Int(rawHex.dropFirst(2), radix: 16),
                      targetChainId > 0 else {
                    sendResponse(id: id, result: nil, error: ["code": -32602, "message": "Invalid chainId parameter"], to: connection)
                    return
            }

            // 3. 如果当前已经处于目标链，直接返回成功 (null)
            if targetChainId == currentChain.chainId {
                sendResponse(id: id, result: NSNull(), error: nil, to: connection)
                return
            }
            
            // 4. 尝试切换到本地已配置的链（找不到时抛出 code: 4902）
            DispatchQueue.main.async {
                do {
                    try DatastoreManager.shared.switchChain(to: targetChainId)
                    self.sendResponse(id: id, result: NSNull(), error: nil, to: connection)
                    self.broadcastChainChanged()
                } catch {
                    // 返回标准 EIP-3326 错误码 4902，触发 DApp 自动调用 wallet_addEthereumChain
                    let err4902 = "Unrecognized chain ID \"\(rawHex)\". Try adding the chain using wallet_addEthereumChain first."
                    self.sendResponse(id: id, result: nil, error: ["code": 4902, "message": err4902], to: connection)
                }
            }
            
            return
        }
        
        if method == "wallet_getCapabilities" {
            // 静默返回空字典，告知 DApp 按标准 EOA 钱包模式交互，不弹窗
            sendResponse(id: id, result: [String: Any](), error: nil, to: connection)
            return
        }
        
        // 第二层：防呆隐私保护（必须“已解锁”且“该域名曾授权过”才返回地址）
        if method == "eth_accounts" || method == "wallet_getPermissions" {
            let canExpose = isUnlocked && isOriginAuthorized(origin)
            let result: [Any] = canExpose ? (method == "eth_accounts" ? [walletAddress] : [["parentCapability": "eth_accounts"]]) : []
            sendResponse(id: id, result: result, error: nil, to: connection)
            return
        }
        
        // 精准拦截: ERC-20 Permit2 离线授权，逼迫 Uniswap 降级为安全的链上 approve()
        // 非 Permit2（如 OpenSea Seaport 订单），放行进入待确认队列！
        if method == "eth_signTypedData_v4" {
            // 动态读取设置中的开关状态（默认为 true 开启拦截）
            let shouldBlockPermit2 = UserDefaults.standard.object(forKey: "quill_block_permit2") as? Bool ?? true
            if shouldBlockPermit2 && isPermit2TypedData(params: json["params"]) {
                print("安全拦截：已精确屏蔽来自 \(origin) 的 ERC-20 Permit2 授权请求")
                let message = "ERC-20 Permit2 off-chain approval is blocked."
                sendResponse(id: id, result: nil, error: ["code": 4200, "message": message], to: connection)
                return
            }
        }
        
        // 第三层：需要用户交互的授权与签名（挂起请求，唤醒菜单栏提示）
        let paramsData = (try? JSONSerialization.data(withJSONObject: json["params"] ?? [], options: .prettyPrinted)) ?? Data()
        let paramsStr = String(data: paramsData, encoding: .utf8) ?? "{}"

        let newReq = PendingSignRequest(
            id: id,
            origin: origin,
            method: method,
            rawParams: paramsStr,
            connection: connection
        )

        // 避免同一 ID 重复入队，安全追加到队列尾部
        if !self.requestQueue.contains(where: { $0.id == id && $0.origin == origin }) {
            self.requestQueue.append(newReq)
            self.onRequestUpdate?()
        }

        NSApp.activate(ignoringOtherApps: true)
    }
    
    // helper method
    func sendError(id: Int, code: Int, message: String, to: NWConnection?) {
        self.sendResponse(id: id, result: nil, error: [ "code": code, "message": message], to: to)
    }
    
    func sendResponse(id: Int, result: Any?, error: [String: Any]?, to connection: NWConnection?) {
        // 如果是内部本地发起的请求（connection 为 nil），直接静默跳过网络回传
        guard let connection = connection else { return }
        var payload: [String: Any] = ["jsonrpc": "2.0", "id": id]
        if let result = result { payload["result"] = result }
        if let error = error { payload["error"] = error }

        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "rpc", metadata: [metadata])

        connection.send(content: data, contentContext: context, isComplete: true, completion: .idempotent)

        // 精准移除刚刚处理完的这一条请求（如果队列里还有第二条请求，会自动无缝显示下一条）
        self.requestQueue.removeAll { $0.id == id }
        self.onRequestUpdate?()
    }
    
    /// 精准检测 EIP-712 请求是否属于 ERC-20 Permit / Permit2 授权
    private func isPermit2TypedData(params: Any?) -> Bool {
        // eth_signTypedData_v4 的 params 格式为 ["0x用户地址", "{...EIP712 JSON字符串...}"]
        guard let arr = params as? [Any], arr.count >= 2,
              let jsonString = arr[1] as? String,
              let data = jsonString.data(using: .utf8),
              let typedObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }

        // 1. 检查 primaryType（涵盖 Uniswap Permit2 及传统 EIP-2612 Permit）
        let blockedPrimaryTypes: Set<String> = ["PermitSingle", "PermitBatch", "Permit", "PermitDetails"]
        if let primaryType = typedObj["primaryType"] as? String, blockedPrimaryTypes.contains(primaryType) {
            return true
        }

        // 2. 检查 verifyingContract 是否为 Uniswap Permit2 全链统一官方合约地址
        if let domain = typedObj["domain"] as? [String: Any],
           let contract = domain["verifyingContract"] as? String,
           contract.lowercased() == "0x000000000022d473030f116ddee9f6b43ac78ba3" {
            return true
        }

        return false
    }

}

