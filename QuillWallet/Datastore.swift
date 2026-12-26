import Foundation

/// 区块链网络配置模型
struct ChainConfig: Identifiable, Codable, Equatable, Hashable {
    var id: Int { chainId }
    let chainId: Int
    var name: String
    var symbol: String
    var rpcURL: String
}

/// 资产类型枚举：native（原生币）、stable（稳定币）、erc20（普通合约代币）
enum TokenType: String, Codable, Hashable {
    case native
    case stable
    case erc20
    case erc721
}

/// 单个 ERC-20 代币信息模型
struct ERC20Token: Identifiable, Codable, Equatable, Hashable {
    var id: String { "\(chainId)_\(contractAddress.lowercased())" } // 以小写合约地址作为唯一主键
    var chainId: Int              // 所属链 ID（强制有值，默认主网 1）
    var contractAddress: String   // 42 位 0x 合约地址
    var symbol: String            // 代币符号（如 "USDT", "USDC", "UNI"）
    var name: String              // 代币全称（如 "Tether USD"）
    var decimals: Int             // 小数位数（如 6 或 18）
    var type: TokenType? = .erc20 // 资产类型（可选，兼容旧数据默认 .erc20）
    var icon: String? = nil       // 自定义图标名称（可选）
    var hidden: Bool? = false     // 是否在资产主页隐藏（可选类型，默认 false）
    
    /// 便捷计算属性，统一处理 nil 默认值
    var isHidden: Bool {
        hidden ?? false
    }
    
    var resolvedType: TokenType {
        type ?? .erc20
    }
    
    /// 计算属性：自动决定最终使用的系统图标名称（优先使用自定义 icon，否则按 type 兜底）
    var displayIcon: String {
        if let custom = icon?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        switch resolvedType {
        case .native:
            return "diamond.fill"
        case .stable:
            return "dollarsign.circle.fill"
        case .erc20:
            return "sparkles"
        case .erc721:
            return "photo.artframe"
        }
    }
}

// 1. 定义联系人模型（或者放在 AddressBookStore.swift 中均可）
struct ContactItem: Identifiable, Codable, Equatable, Hashable {
    var id: String { address.lowercased() }
    var name: String
    var address: String
}

/// 单个代币的余额与法币估值信息
struct TokenBalanceInfo {
    let balance: String
    let usdValue: String
}

// Gas fee config
struct ChainPreference: Codable, Equatable, Identifiable {
    var id: Int { chainId }
    let chainId: Int
    // gas
    var selectedTier: String? = "normal" // "normal" | "fast" | "custom"
    var maxFeeGwei: Double? = 0
    var maxPriorityGwei: Double? = 0
}

/// 顶层持久化存储模型（方便日后向 store.json 扩展其他非敏感数据）
private struct WalletStoreData: Codable {
    var erc20Tokens: [ERC20Token]? = []
    var contacts: [ContactItem]? = []
    var authorizedOrigins: [String]? = [] // 新增：已授权的 DApp 域名列表
    var chains: [ChainConfig]? = []    // 新增：网络列表
    var activeChainId: Int? = 1        // 新增：当前激活链 ID
    var chainPreferences: [ChainPreference]? = [] // 自定义Gas
}

/// 钱包非敏感数据持久化管理器（读写 store.json）
final class DatastoreManager: ObservableObject {
    static let shared = DatastoreManager()
    static let nativeTokenAddress = "0x0000000000000000000000000000000000000000"

    @Published var erc20Tokens: [ERC20Token] = []
    
    // chains
    @Published var chains: [ChainConfig] = []
    @Published var currentChain: ChainConfig = defaultChains[0]

    private let fileManager = FileManager.default
    private let storeFileURL: URL

    private init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let vaultDir = appSupport.appendingPathComponent("QuillWallet", isDirectory: true)
        if !fileManager.fileExists(atPath: vaultDir.path) {
            try? fileManager.createDirectory(at: vaultDir, withIntermediateDirectories: true)
        }
        
        self.storeFileURL = vaultDir.appendingPathComponent("store.json")
        loadFromDisk()
    }

    // - ERC-20 Token 增删改查 (CRUD)

    /// 增：添加新的 ERC-20 代币（自动校验地址格式并防重）
    func addToken(_ token: ERC20Token) throws {
        let cleanAddr = token.contractAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSymbol = token.symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = token.name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleanAddr.hasPrefix("0x"), cleanAddr.count == 42 else {
            throw NSError(domain: "Datastore", code: -1, userInfo: [NSLocalizedDescriptionKey: "无效的 ERC-20 合约地址"])
        }
        guard !cleanSymbol.isEmpty else {
            throw NSError(domain: "Datastore", code: -2, userInfo: [NSLocalizedDescriptionKey: "代币符号不能为空"])
        }
        guard !erc20Tokens.contains(where: {
            $0.chainId == token.chainId && $0.contractAddress.lowercased() == cleanAddr.lowercased()
        }) else {
            throw NSError(domain: "Datastore", code: -3, userInfo: [NSLocalizedDescriptionKey: "该代币已存在，无需重复添加"])
        }

        let normalizedToken = ERC20Token(
            chainId: token.chainId,
            contractAddress: cleanAddr,
            symbol: cleanSymbol.uppercased(),
            name: cleanName.isEmpty ? cleanSymbol.uppercased() : cleanName,
            decimals: token.decimals,
            hidden: token.hidden ?? false
        )

        erc20Tokens.append(normalizedToken)
        try saveToDisk()
    }

    /// 删：根据合约地址移除指定 ERC-20 代币
    func removeToken(_ chainId: Int, contractAddress: String) throws {
        let target = contractAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        erc20Tokens.removeAll {
            $0.chainId == chainId && $0.contractAddress.lowercased() == target
        }
        try saveToDisk()
    }

    /// 改：仅更新指定代币的 hidden 隐藏状态
    func setTokenHidden(_ chainId: Int, contractAddress: String, hidden: Bool) throws {
        let target = contractAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let index = erc20Tokens.firstIndex(where: {
            $0.chainId == chainId && $0.contractAddress.lowercased() == target
        }) else {
            throw NSError(domain: "Datastore", code: -4, userInfo: [NSLocalizedDescriptionKey: "未找到指定的代币"])
        }

        erc20Tokens[index].hidden = hidden
        try saveToDisk()
    }

    /// 查（单条）：根据合约地址查询代币详情
    func getToken(_ chainId: Int, byAddress contractAddress: String) -> ERC20Token? {
        let target = contractAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return erc20Tokens.first { $0.chainId == chainId && $0.contractAddress.lowercased() == target }
    }

    /// 查（全部）：返回当前所有已添加的 ERC-20 代币列表
    func getAllTokens(_ chainId: Int) -> [ERC20Token] {
        if chainId == 0 {
            return erc20Tokens
        } else {
            return erc20Tokens.filter { $0.chainId == chainId }
        }
    }

    /// 查（仅可见）：返回主页需要展示的未隐藏代币列表
    func visibleTokens(_ chainId: Int) -> [ERC20Token] {
        if chainId == 0 {
            return erc20Tokens.filter { !$0.isHidden }
        } else {
            return erc20Tokens.filter { !$0.isHidden && $0.chainId == chainId }
        }
    }
    
    // 第一级 Key: "\(chainId)_\(ownerAddress.lowercased())"
    // 第二级 Key: 小写代币合约地址（原生主币为 "0x0000000000000000000000000000000000000000"）
    @Published var balanceCache: [String: [String: TokenBalanceInfo]] = [:]

    /// 返回 [contractAddress(小写) : TokenBalanceInfo] 映射，暂未实现，返回空字典
    func getTokenBalanceMap(_ chainId: Int, accountAddress: String) -> [String: TokenBalanceInfo] {
        let key = "\(currentChain.chainId)_\(accountAddress.lowercased())"
        return balanceCache[key] ?? [:]
    }
    
    /// 获取指定链和账户下的原生主币持仓信息（默认返回 0 余额占位）
    func getNativeBalance(_ chainId: Int, accountAddress: String) -> TokenBalanceInfo {
        let scopeKey = "\(chainId)_\(accountAddress.lowercased())"
        return balanceCache[scopeKey]?[Self.nativeTokenAddress] ?? TokenBalanceInfo(balance: "0.00", usdValue: "")
    }
    
    // 3. 在 DatastoreManager 类内部，将联系人状态和保存方法设为默认 internal 级别：
    @Published var contacts: [ContactItem] = []
    @Published var authorizedOrigins: [String] = []
    
    // 4. chain preferrences
    @Published var chainPreferences: [ChainPreference] = []

    /// 获取指定链保存的 Gas 偏好
    func getGasPreference(_ chainId: Int) -> ChainPreference? {
        chainPreferences.first { $0.chainId == chainId }
    }
    
    /// 保存或更新指定链的 Gas 偏好并写入磁盘
    func saveGasPreference(_ chainId: Int, tier: String, maxFeeGwei: Double? = 0, maxPriorityGwei: Double? = 0) {
        // 1. 确保该链的配置记录存在，不存在则先插入默认记录
        if !chainPreferences.contains(where: { $0.chainId == chainId }) {
            chainPreferences.append(ChainPreference(chainId: chainId))
        }

        // 2. 统一按下标更新字段
        guard let index = chainPreferences.firstIndex(where: { $0.chainId == chainId }) else { return }
        chainPreferences[index].selectedTier = tier
        
        // custome gas
        if let max = maxFeeGwei, let priority = maxPriorityGwei {
            chainPreferences[index].maxFeeGwei = max
            chainPreferences[index].maxPriorityGwei = priority
        }
        
        // save
        try? saveToDisk()
    }
    
    // - 底层 JSON 原子读写

    private func loadFromDisk() {
        guard fileManager.fileExists(atPath: storeFileURL.path) else {
            setupDefault()
            try? saveToDisk()
            return
        }

        do {
            let data = try Data(contentsOf: storeFileURL)
            let storeData = try JSONDecoder().decode(WalletStoreData.self, from: data)
            self.chains = storeData.chains ?? []
            self.erc20Tokens = storeData.erc20Tokens ?? []
            self.contacts = storeData.contacts ?? []
            self.authorizedOrigins = storeData.authorizedOrigins ?? []
            self.chainPreferences = storeData.chainPreferences ?? []
            
            // setup active chain
            if let chain = self.chains.first(where: { $0.chainId == storeData.activeChainId }) {
                self.currentChain = chain
            }
        } catch {
            print("⚠️ 读取 store.json 失败: \(error.localizedDescription)")
        }
    }

    func saveToDisk() throws {
        let storeData = WalletStoreData(
            erc20Tokens: erc20Tokens,
            contacts: contacts,
            authorizedOrigins: authorizedOrigins,
            chains: chains,
            activeChainId: currentChain.chainId,
            chainPreferences: chainPreferences
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(storeData)
        try data.write(to: storeFileURL, options: .atomic)
    }
    
    // default tokens
    private func setupDefault() {
        // 1. default chains
        self.chains = Self.defaultChains
        
        // 2. 自动为所有内置默认网络生成对应的原生主币
        for chain in Self.defaultChains {
            addNativeToken(for: chain)
        }
        
        // 3. default erc20s
        for token in Self.defaultERC20s {
            erc20Tokens.append(token)
        }
    }
    
    /// 默认网络列表（统一收敛在 DatastoreManager 内部）
    static let defaultChains: [ChainConfig] = [
        ChainConfig(chainId: 1, name: "Ethereum Mainnet", symbol: "ETH", rpcURL: "https://eth.drpc.org"),
        ChainConfig(chainId: 8453, name: "Base", symbol: "ETH", rpcURL: "https://base.drpc.org"),
        ChainConfig(chainId: 42161, name: "Arbitrum One", symbol: "ETH", rpcURL: "https://arbitrum.drpc.org"),
        ChainConfig(chainId: 10, name: "OP Mainnet", symbol: "ETH", rpcURL: "https://optimism.drpc.org"),
        ChainConfig(chainId: 137, name: "Polygon", symbol: "POL", rpcURL: "https://polygon.drpc.org")
    ]
    
    /// 默认ERC20 Tokens
    static let defaultERC20s: [ERC20Token] = [
        ERC20Token(
            chainId: 1,
            contractAddress: "0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2",
            symbol: "WETH",
            name: "Wrapped Ether",
            decimals: 18,
            type: .erc20,
            hidden: false
        ),
        ERC20Token(
            chainId: 1,
            contractAddress: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
            symbol: "USDC",
            name: "USD Coin",
            decimals: 6,
            type: .stable,
            hidden: false
        ),
        ERC20Token(
            chainId: 1,
            contractAddress: "0xdAC17F958D2ee523a2206206994597C13D831ec7",
            symbol: "USDT",
            name: "Tether USD",
            decimals: 6,
            type: .stable,
            hidden: false
        )
    ]
    
    /// 为指定网络自动添加对应的原生主币（若该链已存在 .native 代币则自动跳过）
    func addNativeToken(for chain: ChainConfig) {
        let hasNative = erc20Tokens.contains { $0.chainId == chain.chainId && $0.resolvedType == .native }
        guard !hasNative else { return }

        let normalizedSymbol = chain.symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let nativeToken = ERC20Token(
            chainId: chain.chainId,
            contractAddress: "0x0000000000000000000000000000000000000000",
            symbol: normalizedSymbol.isEmpty ? "ETH" : normalizedSymbol,
            name: chain.name,
            decimals: 18,
            type: .native,
            hidden: false
        )
        erc20Tokens.append(nativeToken)
    }
}

