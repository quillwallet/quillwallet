import Foundation

/// 1. 公开元数据模型（不含私钥，解锁后常驻内存供 UI 列表展示）
struct PublicAccountInfo: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var address: String
}

/// 2. 底层加密存储模型（包含私钥，仅在AES-256-GCM加解密瞬间存在）
private struct VaultAccountRecord: Codable {
    var id: UUID
    var name: String
    var address: String
    var privateKeyHex: String
}

final class KeystoreManager: ObservableObject {
    static let shared = KeystoreManager()
    
    // USB Mode: 把key存储到 USB 设备
    @Published private(set) var isUSBMode: Bool = false
    
    // 内存中只保留不含私钥的公开账户列表
    @Published private(set) var accounts: [PublicAccountInfo] = []
    @Published var activeAccountID: UUID? {
        didSet {
            if !isUSBMode, let id = activeAccountID {
                UserDefaults.standard.set(id.uuidString, forKey: "quill_active_account_id")
            }
        }
    }
    
    // 内存中仅常驻解封后的 32 字节主密钥（用于按需加解密 data.bin）
    private var unlockedMasterKeyHex: String?
    
    private let fileManager = FileManager.default
    private var keyBinURL: URL  = URL(fileURLWithPath: "")
    private var dataBinURL: URL = URL(fileURLWithPath: "")
    
    var hasInitializedVault: Bool {
        fileManager.fileExists(atPath: keyBinURL.path)
    }
    
    var currentAccount: PublicAccountInfo? {
        if let activeID = activeAccountID,
           let matched = accounts.first(where: { $0.id == activeID }) {
            return matched
        }
        return accounts.first
    }
    
    private init() {
        initLocalMode()
    }
    
    /// 开启 USB Mode
    @discardableResult
    func initUSBMode() -> Bool {
        guard let usbRoot = USBStorageMonitor.shared.usbVolumeURL else {
            return false
        }
        
        let vaultDir = usbRoot.appendingPathComponent(".quill", isDirectory: true)
        do {
            if !fileManager.fileExists(atPath: vaultDir.path) {
                try fileManager.createDirectory(at: vaultDir, withIntermediateDirectories: true)
            }
        } catch {
            // 用户拒绝可移动宗卷访问权限或写入失败时，不进入 USB 模式
            return false
        }
        
        lock()
        isUSBMode = true
        self.keyBinURL = vaultDir.appendingPathComponent("key.bin")
        self.dataBinURL = vaultDir.appendingPathComponent("data.bin")
        self.activeAccountID = nil
        return true
    }
    
    /// 收到 USB 拔出通知时调用
    func initLocalMode() {
        lock()
        self.isUSBMode = false
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let vaultDir = appSupport.appendingPathComponent("QuillWallet/.quill", isDirectory: true)
        if !fileManager.fileExists(atPath: vaultDir.path) {
            try? fileManager.createDirectory(at: vaultDir, withIntermediateDirectories: true)
        }
        
        self.keyBinURL = vaultDir.appendingPathComponent("key.bin")
        self.dataBinURL = vaultDir.appendingPathComponent("data.bin")
        
        if let savedIDStr = UserDefaults.standard.string(forKey: "quill_active_account_id") {
            self.activeAccountID = UUID(uuidString: savedIDStr)
        } else {
            self.activeAccountID = nil
        }
    }
    
    // MARK: - 1. 信封 (key.bin) 创建、解锁与锁定
    
    func createEnvelope(password: String) async throws {
        let result = await EthSignerBridge.createEnvelope(password: password)
        switch result {
        case .success(let envelope):
            guard let ksData = envelope.keystoreJSON.data(using: .utf8) else {
                throw NSError(domain: "Keystore", code: -1, userInfo: [NSLocalizedDescriptionKey: "Keystore 编码失败"])
            }
            try ksData.write(to: keyBinURL, options: .atomic)
            
            // 初始化空的加密 data.bin
            try writeVaultRecords([], masterKeyHex: envelope.masterKeyHex)
            
            await MainActor.run {
                self.unlockedMasterKeyHex = envelope.masterKeyHex
                self.accounts = []
            }
        case .failure(let error):
            throw error
        }
    }
    
    func unlockEnvelope(password: String) async throws {
        guard hasInitializedVault else {
            throw NSError(domain: "Keystore", code: -2, userInfo: [NSLocalizedDescriptionKey: "尚未创建钱包信封"])
        }
        
        let ksJSON = try String(contentsOf: keyBinURL, encoding: .utf8)
        let result = await EthSignerBridge.unlockEnvelope(keystoreJSON: ksJSON, password: password)
        
        switch result {
        case .success(let masterKeyHex):
            // 临时解密读取一次，仅提取不含私钥的公开信息留在内存中
            let records = try readVaultRecords(masterKeyHex: masterKeyHex)
            let publicInfos = records.map { PublicAccountInfo(id: $0.id, name: $0.name, address: $0.address) }
            
            await MainActor.run {
                self.unlockedMasterKeyHex = masterKeyHex
                self.accounts = publicInfos
                if self.activeAccountID == nil || !publicInfos.contains(where: { $0.id == self.activeAccountID }) {
                    self.activeAccountID = publicInfos.first?.id
                }
            }
        case .failure(let error):
            throw error
        }
    }
    
    /// 验证旧密码并使用新密码重新封装 key.bin（不改动 data.bin，绝对安全）
    func changePassword(oldPassword: String, newPassword: String) async throws {
        guard hasInitializedVault else {
            throw NSError(domain: "Keystore", code: -2, userInfo: [NSLocalizedDescriptionKey: "未找到信封文件"])
        }

        // 1. 先用旧密码验证并解封出原有的 32 字节主密钥
        let oldKS = try String(contentsOf: keyBinURL, encoding: .utf8)
        let unlockRes = await EthSignerBridge.unlockEnvelope(keystoreJSON: oldKS, password: oldPassword)

        guard case .success(let masterKeyHex) = unlockRes else {
            throw NSError(domain: "Keystore", code: -8, userInfo: [NSLocalizedDescriptionKey: "当前旧密码错误"])
        }

        // 2. 用原有的 masterKeyHex + 新密码重新生成 Keystore JSON
        let rewrapRes = await EthSignerBridge.wrapEnvelope(masterKeyHex: masterKeyHex, newPassword: newPassword)
        switch rewrapRes {
        case .success(let newKSJSON):
            guard let ksData = newKSJSON.data(using: .utf8) else { return }
            // 3. 原子替换覆盖 key.bin
            try ksData.write(to: keyBinURL, options: .atomic)
            await MainActor.run {
                self.unlockedMasterKeyHex = masterKeyHex
            }
        case .failure(let err):
            throw err
        }
    }

    
    func lock() {
        unlockedMasterKeyHex = nil
        accounts.removeAll()
    }
    
    // MARK: - 2. 按需临时解密提取私钥（仅在签名瞬间调用，用完即销毁）

    /// 每次签名时调用：临时解密 data.bin 取出指定地址的私钥，函数返回后局部变量自动释放
    func fetchPrivateKey(forAddress address: String) throws -> String {
        guard let masterKey = unlockedMasterKeyHex else {
            throw NSError(domain: "Keystore", code: -6, userInfo: [NSLocalizedDescriptionKey: "钱包处于锁定状态，无法读取私钥"])
        }

        let records = try readVaultRecords(masterKeyHex: masterKey)
        guard let target = records.first(where: { $0.address.lowercased() == address.lowercased() }) else {
            throw NSError(domain: "Keystore", code: -7, userInfo: [NSLocalizedDescriptionKey: "未找到对应地址的私钥"])
        }
        return target.privateKeyHex
    }

    // MARK: - 3. 加密数据库 (data.bin) 增删改查（每次均临时解密 -> 修改 -> 重新加密写入）

    func addAccount(name: String, privateKeyHex: String) throws -> PublicAccountInfo {
        guard let masterKey = unlockedMasterKeyHex else {
            throw NSError(domain: "Keystore", code: -6, userInfo: [NSLocalizedDescriptionKey: "钱包已锁定"])
        }

        let cleanPriv = privateKeyHex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "")
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanName.isEmpty else {
            throw NSError(domain: "Keystore", code: -3, userInfo: [NSLocalizedDescriptionKey: "账户名称不能为空"])
        }

        // 调用 EthSignerBridge.deriveAddress(from:) 直接获取推导地址
        let derivedAddress = EthSignerBridge.deriveAddress(from: cleanPriv)
        guard derivedAddress.hasPrefix("0x"), derivedAddress.count == 42 else {
            throw NSError(domain: "Keystore", code: -4, userInfo: [NSLocalizedDescriptionKey: "无效的 64 位以太坊私钥"])
        }

        // 1. 临时解密读取完整记录
        var records = try readVaultRecords(masterKeyHex: masterKey)
        if records.contains(where: { $0.address.lowercased() == derivedAddress.lowercased() }) {
            throw NSError(domain: "Keystore", code: -5, userInfo: [NSLocalizedDescriptionKey: "该账户地址已存在"])
        }

        // 2. 追加新记录并重新加密写入 data.bin
        let newRecord = VaultAccountRecord(id: UUID(), name: cleanName, address: derivedAddress, privateKeyHex: cleanPriv)
        records.append(newRecord)
        try writeVaultRecords(records, masterKeyHex: masterKey)

        // 3. 仅将公开元数据同步到内存列表
        let publicInfo = PublicAccountInfo(id: newRecord.id, name: newRecord.name, address: newRecord.address)
        accounts.append(publicInfo)
        activeAccountID = publicInfo.id
        return publicInfo
    }

    func updateAccountName(id: UUID, newName: String) throws {
        guard let masterKey = unlockedMasterKeyHex else { return }
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }

        var records = try readVaultRecords(masterKeyHex: masterKey)
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }

        records[idx].name = cleanName
        try writeVaultRecords(records, masterKeyHex: masterKey)

        if let pubIdx = accounts.firstIndex(where: { $0.id == id }) {
            accounts[pubIdx].name = cleanName
        }
    }

    func deleteAccount(id: UUID) throws {
        guard let masterKey = unlockedMasterKeyHex else { return }

        var records = try readVaultRecords(masterKeyHex: masterKey)
        records.removeAll { $0.id == id }
        try writeVaultRecords(records, masterKeyHex: masterKey)

        accounts.removeAll { $0.id == id }
        if activeAccountID == id {
            activeAccountID = accounts.first?.id
        }
    }

    // MARK: - 私有底层读写辅助

    private func writeVaultRecords(_ records: [VaultAccountRecord], masterKeyHex: String) throws {
        let jsonData = try JSONEncoder().encode(records)
        guard let plainJSON = String(data: jsonData, encoding: .utf8) else { return }

        switch EthSignerBridge.encryptData(masterKeyHex: masterKeyHex, plaintext: plainJSON) {
        case .success(let cipherBase64):
            try cipherBase64.data(using: .utf8)?.write(to: dataBinURL, options: .atomic)
        case .failure(let error):
            throw error
        }
    }

    private func readVaultRecords(masterKeyHex: String) throws -> [VaultAccountRecord] {
        guard fileManager.fileExists(atPath: dataBinURL.path) else { return [] }

        let cipherBase64 = try String(contentsOf: dataBinURL, encoding: .utf8)
        switch EthSignerBridge.decryptData(masterKeyHex: masterKeyHex, cipherBase64: cipherBase64) {
        case .success(let plainJSON):
            guard let data = plainJSON.data(using: .utf8) else { return [] }
            return try JSONDecoder().decode([VaultAccountRecord].self, from: data)
        case .failure(let error):
            throw error
        }
    }
}

