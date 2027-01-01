import Foundation

/// 交易核心业务意图枚举（UI 层只需 switch 此枚举即可直观展示）
enum TxIntent {
    /// 1. 原生 ETH 转账
    case nativeTransfer(
        recipientAddress: String,
        contactName: String?,
        ethAmountText: String
    )

    /// 2. ERC-20 代币转账 (0xa9059cbb)
    case erc20Transfer(
        tokenContract: String,
        tokenSymbol: String,
        tokenName: String,
        tokenType: TokenType,
        decimals: Int,
        recipientAddress: String,
        contactName: String?,
        formattedAmount: String,
        isKnownToken: Bool
    )
    
    /// 新增 1：ERC-20 代币授权 (0x095ea7b3)
    case erc20Approve(
        tokenContract: String,
        tokenSymbol: String,
        tokenName: String,
        decimals: Int,
        spenderAddress: String,
        spenderContactName: String?,
        formattedAllowance: String,
        isUnlimited: Bool,
        isRevoke: Bool,
        isKnownToken: Bool
    )

    /// 新增 2：NFT 全系列授权 / 撤销 (0xa22cb465)
    case nftApprovalForAll(
        nftContract: String,
        operatorAddress: String,
        operatorContactName: String?,
        isApproved: Bool // true = 授予全部权限（高危），false = 撤销授权（安全）
    )
    
    /// 新增 3：Permit2 授权 / 撤销 (0x87517c45)
    case permit2Approve(
        permit2Contract: String,
        tokenContract: String,
        tokenSymbol: String,
        tokenName: String,
        decimals: Int,
        spenderAddress: String,
        spenderContactName: String?,
        formattedAllowance: String,
        expirationText: String,
        isUnlimited: Bool,
        isRevoke: Bool,
        isKnownToken: Bool
    )

    /// 3. 通用智能合约调用
    case contractInteraction(
        contractAddress: String,
        contactName: String?,
        ethValueText: String,
        methodSelector: String
    )
}

struct FormattedAssetChange: Identifiable {
    let id: String
    let displayTitle: String   // 如 "ETH"、"USDC"、"BAYC #8842"
    let formattedDelta: String // 如 "-100.50"、"+0.042"、"-1 NFT"
    let isPositive: Bool
    let isUnverified: Bool     // 不在本地白名单的陌生 ERC20/ERC721 标记
    let contractAddress: String
    let tokenInfo: BridgeTokenInfo?    // 批量查回的原始元数据（symbol/name/decimals），供一键加入白名单直接使用
}

enum TxSimulationState {
    case idle
    case loading
    case success
    case reverted
    case failure
    case estimated // 仅完成 Gas 预估校验，未执行资产变动仿真
}

struct TxSimulationResult {
    var state: TxSimulationState = .idle
    var gasUsed: UInt64 = 0
    var changes: [FormattedAssetChange] = []
    var revertReason: String? = nil
    var errorMessage: String? = nil
}

/// 交易意图解释器（纯静态无状态解析引擎）
enum TxIntentInterpreter {
    @MainActor
    private static var tokenInfoCache: [String: FetchedTokenMetadata] = [:] // Key: "\(chainId)_\(contractLower)"
    
    @MainActor
    private static func getTokenInfo(
        _ chainId: Int,
        contractLower: String,
        datastore: DatastoreManager,
        rpcURL: String
    ) async -> FetchedTokenMetadata? {
        let cacheKey = "\(chainId)_\(contractLower)"

        // 1. 优先命中内存缓存（0 延迟，零 RPC 请求）
        if let cached = tokenInfoCache[cacheKey] {
            return cached
        }

        // 2. 缓存未命中时向链上查询，并写入内存缓存（不写入 Datastore 磁盘白名单）
        if let fetched = await datastore.fetchTokenMetadata(contractAddress: contractLower, rpcURL: rpcURL) {
            tokenInfoCache[cacheKey] = fetched
            return fetched
        }
        return nil
    }
    
    /// 核心调度入口：按交易特征分发给对应的独立解析方法
    @MainActor
    static func interpret(
        tx: ParsedEthTransaction,
        datastore: DatastoreManager = .shared,
        rpcURL: String
    ) async -> TxIntent {
        let cleanData = tx.rawDataHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. 优先匹配标准 ERC-20 transfer(address,uint256)
        if cleanData.hasPrefix("0xa9059cbb"), cleanData.count == 138 {
            return await parseERC20Transfer(tx: tx, cleanData: cleanData, datastore: datastore, rpcURL: rpcURL)
        }
        
        // 2. ERC-20 approve(address,uint256)
        if cleanData.hasPrefix("0x095ea7b3"), cleanData.count == 138 {
            return await parseERC20Approve(tx: tx, cleanData: cleanData, datastore: datastore, rpcURL: rpcURL)
        }

        // 3. ERC-721 / ERC-1155 setApprovalForAll(address,bool)
        if cleanData.hasPrefix("0xa22cb465"), cleanData.count == 138 {
            return parseNFTApprovalForAll(tx: tx, cleanData: cleanData, datastore: datastore)
        }
        
        // 3. Permit2 approve(address,address,uint160,uint48)
        if cleanData.hasPrefix("0x87517c45"), cleanData.count == 266 {
            return await parsePermit2Approve(tx: tx, cleanData: cleanData, datastore: datastore, rpcURL: rpcURL)
        }

        // 2. 空 calldata 匹配原生 ETH 转账
        if cleanData.isEmpty || cleanData == "0x" {
            return parseNativeTransfer(tx: tx, datastore: datastore)
        }

        // 3. 兜底匹配通用智能合约交互
        return parseContractInteraction(tx: tx, cleanData: cleanData, datastore: datastore)
    }

    /// 解析 1：原生 ETH 转账
    @MainActor
    private static func parseNativeTransfer(
        tx: ParsedEthTransaction,
        datastore: DatastoreManager
    ) -> TxIntent {
        let contact = datastore.getContactName(forAddress: tx.toAddress)
        return .nativeTransfer(
            recipientAddress: tx.toAddress,
            contactName: contact,
            ethAmountText: tx.rawValueHex //formatHexAmount(tx.rawValueHex, decimals: 18)
        )
    }

    /// 解析 2：ERC-20 代币转账 (0xa9059cbb)
    @MainActor
    private static func parseERC20Transfer(
        tx: ParsedEthTransaction,
        cleanData: String,
        datastore: DatastoreManager,
        rpcURL: String
    ) async -> TxIntent {
        let contractLower = tx.toAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let payload = String(cleanData.dropFirst(10)) // 去掉 "0xa9059cbb"
        let rawToHex = String(payload.prefix(64))
        let rawAmountHex = String(payload.suffix(64))
        let chainId = Int(tx.chainId)

        // 提取真实收款人地址（后 40 位 hex + "0x"）并反查地址簿
        let recipientAddr = "0x" + String(rawToHex.suffix(40))
        let recipientContact = datastore.getContactName(forAddress: recipientAddr)
        
        // token info
        var symbol = "UNKNOWN"
        var name = "UNKNOWN ERC20 Token"
        var decimals = 18
        var isKnown = false
        
        // known token
        if let knownToken = datastore.getToken(chainId, byAddress: contractLower) {
            symbol = knownToken.symbol
            name = knownToken.name
            decimals = knownToken.decimals
            isKnown = true
        }
        // unknown token: check on chain
        else if let unknownToken = await getTokenInfo(chainId, contractLower: contractLower, datastore: datastore, rpcURL: rpcURL) {
            symbol = unknownToken.symbol
            name = unknownToken.name
            decimals = unknownToken.decimals
        }
        return .erc20Transfer(
            tokenContract: tx.toAddress,
            tokenSymbol:symbol,
            tokenName: name,
            tokenType: .erc20,
            decimals: decimals,
            recipientAddress: recipientAddr,
            contactName: recipientContact,
            formattedAmount: formatHexAmount(rawAmountHex, decimals: decimals),
            isKnownToken: isKnown
        )
    }
    
    /// 解析 ERC-20 approve(address spender, uint256 value)
    @MainActor
    private static func parseERC20Approve(
        tx: ParsedEthTransaction,
        cleanData: String,
        datastore: DatastoreManager,
        rpcURL: String
    ) async -> TxIntent {
        let contractLower = tx.toAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let payload = String(cleanData.dropFirst(10)) // 去掉 "0x095ea7b3"
        let rawSpenderHex = String(payload.prefix(64))
        let rawValueHex = String(payload.suffix(64))
        let chainId = Int(tx.chainId)

        let spenderAddr = "0x" + String(rawSpenderHex.suffix(40))
        let spenderContact = datastore.getContactName(forAddress: spenderAddr)

        // 判断是否为“无限额度授权”（超过 2^128，如 ffff...ffff，行业通用判定标准）
        let nonZeroPrefix = rawValueHex.drop(while: { $0 == "0" })
        let isRevoke = nonZeroPrefix.isEmpty
        let isUnlimited = nonZeroPrefix.count > 32
        
        // token info
        var symbol = "UNKNOWN"
        var name = "UNKNOWN ERC20 Token"
        var decimals = 18
        var isKnown = false
        
        // known token
        if let knownToken = datastore.getToken(chainId, byAddress: contractLower) {
            symbol = knownToken.symbol
            name = knownToken.name
            decimals = knownToken.decimals
            isKnown = true
        }
        // unknown token: check on chain
        else if let unknownToken = await getTokenInfo(chainId, contractLower: contractLower, datastore: datastore, rpcURL: rpcURL) {
            symbol = unknownToken.symbol
            name = unknownToken.name
            decimals = unknownToken.decimals
        }
        // format allowance
        var allowanceText = formatHexAmount(rawValueHex, decimals: decimals)
        if isRevoke {
            allowanceText = "0 (撤销授权)"
        }
        if isUnlimited {
            allowanceText = "无限额度 (Unlimited)"
        }
        return .erc20Approve(
            tokenContract: tx.toAddress,
            tokenSymbol: symbol,
            tokenName: name,
            decimals: decimals,
            spenderAddress: spenderAddr,
            spenderContactName: spenderContact,
            formattedAllowance: allowanceText,
            isUnlimited: isUnlimited,
            isRevoke: isRevoke,
            isKnownToken: isKnown
        )
    }
    
    /// 解析 ERC-721 / ERC-1155 setApprovalForAll(address operator, bool approved)
    @MainActor
    private static func parseNFTApprovalForAll(
        tx: ParsedEthTransaction,
        cleanData: String,
        datastore: DatastoreManager
    ) -> TxIntent {
        let payload = String(cleanData.dropFirst(10)) // 去掉 "0xa22cb465"
        let rawOperatorHex = String(payload.prefix(64))
        let rawBoolHex = String(payload.suffix(64))

        let operatorAddr = "0x" + String(rawOperatorHex.suffix(40))
        let operatorContact = datastore.getContactName(forAddress: operatorAddr)
        let isApproved = (rawBoolHex.last == "1")

        return .nftApprovalForAll(
            nftContract: tx.toAddress,
            operatorAddress: operatorAddr,
            operatorContactName: operatorContact,
            isApproved: isApproved
        )
    }
    
    /// 解析 Permit2 approve(address token, address spender, uint160 amount, uint48 expiration)
    @MainActor
    private static func parsePermit2Approve(
        tx: ParsedEthTransaction,
        cleanData: String,
        datastore: DatastoreManager,
        rpcURL: String
    ) async -> TxIntent {
        let payload = String(cleanData.dropFirst(10)) // 去掉 "0x87517c45"
        let rawTokenHex = String(payload.prefix(64))
        let rawSpenderHex = String(payload.dropFirst(64).prefix(64))
        let rawAmountHex = String(payload.dropFirst(128).prefix(64))
        let rawExpirationHex = String(payload.dropFirst(192).prefix(64))
        let chainId = Int(tx.chainId)

        let tokenAddr = "0x" + String(rawTokenHex.suffix(40))
        let tokenLower = tokenAddr.lowercased()
        let spenderAddr = "0x" + String(rawSpenderHex.suffix(40))
        let spenderContact = datastore.getContactName(forAddress: spenderAddr)

        // uint160 判定：全 0 为撤销；非零高位超过 20 个 hex 字符（即 > 2^80）或接近 uint160 最大值视为无限额度
        let nonZeroPrefix = rawAmountHex.drop(while: { $0 == "0" })
        let isRevoke = nonZeroPrefix.isEmpty
        let isUnlimited = nonZeroPrefix.count > 24

        // 查询代币元数据（优先本地白名单，其次链上缓存查询）
        var symbol = "UNKNOWN"
        var name = "UNKNOWN ERC20 Token"
        var decimals = 18
        var isKnown = false

        if let knownToken = datastore.getToken(chainId, byAddress: tokenLower) {
            symbol = knownToken.symbol
            name = knownToken.name
            decimals = knownToken.decimals
            isKnown = true
        } else if let unknownToken = await getTokenInfo(chainId, contractLower: tokenLower, datastore: datastore, rpcURL: rpcURL) {
            symbol = unknownToken.symbol
            name = unknownToken.name
            decimals = unknownToken.decimals
        }

        var allowanceText = formatHexAmount(rawAmountHex, decimals: decimals)
        if isRevoke {
            allowanceText = "0 (撤销授权)"
        } else if isUnlimited {
            allowanceText = "无限额度 (Unlimited)"
        }

        let expirationText = formatPermit2Expiration(rawExpirationHex, isRevoke: isRevoke)

        return .permit2Approve(
            permit2Contract: tx.toAddress,
            tokenContract: tokenAddr,
            tokenSymbol: symbol,
            tokenName: name,
            decimals: decimals,
            spenderAddress: spenderAddr,
            spenderContactName: spenderContact,
            formattedAllowance: allowanceText,
            expirationText: expirationText,
            isUnlimited: isUnlimited,
            isRevoke: isRevoke,
            isKnownToken: isKnown
        )
    }

    /// 解析 uint48 秒级过期时间戳
    private static func formatPermit2Expiration(_ rawExpirationHex: String, isRevoke: Bool) -> String {
        let u48Hex = String(rawExpirationHex.suffix(12))
        guard let timestamp = UInt64(u48Hex, radix: 16), timestamp > 0 else {
            return isRevoke ? "立即失效" : "未设置"
        }
        // 超过 2100-01-01 (4102444800) 视为永久有效
        if timestamp >= 4_102_444_800 {
            return "永久有效 (Unlimited)"
        }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// 解析 3：通用智能合约交互
    @MainActor
    private static func parseContractInteraction(
        tx: ParsedEthTransaction,
        cleanData: String,
        datastore: DatastoreManager
    ) -> TxIntent {
        let selector = cleanData.count >= 10 ? String(cleanData.prefix(10)) : cleanData
        let contact = datastore.getContactName(forAddress: tx.toAddress)
        return .contractInteraction(
            contractAddress: tx.toAddress,
            contactName: contact,
            ethValueText: tx.rawValueHex,
            methodSelector: selector
        )
    }

    // 数值格式化辅助方法

    private static func formatCleanETH(_ value: Double) -> String {
        let formatted = String(format: "%.6f", value)
            .replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
        return formatted.isEmpty ? "0" : formatted
    }

    /// 高精度大整数十六进制换算为十进制可读字符串（防止 UInt64 溢出，支持任意代币精度）
    private static func formatHexAmount(_ valueHex: String, decimals: Int) -> String {
        let cleanValueHex = valueHex.lowercased().replacingOccurrences(of: "0x", with: "")
        let trimmed = cleanValueHex.drop(while: { $0 == "0" })
        guard !trimmed.isEmpty else { return "0" }

        var total = Decimal(0)
        for char in trimmed {
            guard let digit = Int(String(char), radix: 16) else { continue }
            total = total * 16 + Decimal(digit)
        }

        let divisor = pow(Decimal(10), decimals)
        let result = total / divisor

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = min(decimals, 6)
        formatter.groupingSeparator = ""
        return formatter.string(from: NSDecimalNumber(decimal: result)) ?? "0"
    }
    
    /// 异步执行合约调用仿真，并返回格式化后的资产变动状态（自动优先匹配本地白名单，缺失代币自动批量拉取元数据）
    static func simulateContractCall(
        from: String,
        to: String,
        valueHex: String,
        dataHex: String,
        chainId: Int,
        rpcURL: String
    ) async -> TxSimulationResult {
        let req = SimulateTxRequest(
            rpcUrl: rpcURL,
            from: from,
            to: to,
            valueHex: valueHex,
            dataHex: dataHex,
            gasHex: nil
        )

        switch await EthSignerBridge.simulateV1(rpcURL: rpcURL, request: req) {
        case .success(let res):
            switch res.status {
            case "reverted":
                return TxSimulationResult(state: .reverted, revertReason: res.revertReason ?? "合约执行回滚")
            case "success":
                let formatted = await formatSimulationChanges(res.changes, chainId: chainId, rpcURL: rpcURL)
                return TxSimulationResult(
                    state: .success,
                    gasUsed: res.gasUsed,
                    changes: formatted
                )
            case "estimated":
                return TxSimulationResult(state: .estimated, gasUsed: res.gasUsed)
            default: // case faulure
                return TxSimulationResult(state: .failure, errorMessage: res.revertReason ?? "网络错误")
            }
        case .failure(let error):
            print("❌ [SimulateV1] 调用失败: \(error.localizedDescription)")
            return TxSimulationResult(state: .failure, errorMessage: error.localizedDescription)
        }
    }

    // - 私有格式化与元数据补全辅助

    private static func formatSimulationChanges(_ changes: [BridgeAssetChangeItem], chainId: Int, rpcURL: String) async -> [FormattedAssetChange] {
        guard !changes.isEmpty else { return [] }

        // 1. 筛选本地未缓存的 ERC20 / ERC721 地址，单次批量请求补齐元数据
        let missingAddrs = changes.compactMap { item -> String? in
            guard item.assetType != "ETH" else { return nil }
            return DatastoreManager.shared.getToken(chainId, byAddress: item.contractAddress) == nil ? item.contractAddress : nil
        }

        var fetchedMap: [String: BridgeTokenInfo] = [:]
        if !missingAddrs.isEmpty,
           case .success(let infos) = await EthSignerBridge.fetchTokenInfoBatch(rpcURL: rpcURL, tokenAddresses: missingAddrs) {
            for (addr, info) in zip(missingAddrs, infos) {
                fetchedMap[addr.lowercased()] = info
            }
        }

        // 2. 转出项排前、转入项排后，转换为界面直接可用的模型
        let sorted = changes.sorted { !$0.isPositive && $1.isPositive }
        return sorted.map { item in
            if item.assetType == "ETH" {
                return FormattedAssetChange(
                    id: item.id,
                    displayTitle: "ETH",
                    formattedDelta: formatDecimalDelta(raw: item.rawDelta, decimals: 18),
                    isPositive: item.isPositive,
                    isUnverified: false,
                    contractAddress: "",
                    tokenInfo: nil
                )
            }

            let localToken = DatastoreManager.shared.getToken(chainId, byAddress: item.contractAddress)
            let remoteInfo = fetchedMap[item.contractAddress.lowercased()]
            let isVerified = (localToken != nil)

            if item.assetType == "ERC721" {
                let collectionName = localToken?.symbol ?? (remoteInfo?.symbol.isEmpty == false ? remoteInfo!.symbol : "NFT")
                return FormattedAssetChange(
                    id: item.id,
                    displayTitle: "\(collectionName) #\(item.tokenId ?? "")",
                    formattedDelta: item.isPositive ? "+1" : "-1",
                    isPositive: item.isPositive,
                    isUnverified: !isVerified,
                    contractAddress: item.contractAddress,
                    tokenInfo: remoteInfo
                )
            }

            let symbol = localToken?.symbol
                ?? (remoteInfo?.symbol.isEmpty == false ? remoteInfo!.symbol : "\(item.contractAddress.prefix(6))...\(item.contractAddress.suffix(4))")
            let decimals = localToken?.decimals ?? Int(remoteInfo?.decimals ?? 18)

            return FormattedAssetChange(
                id: item.id,
                displayTitle: symbol,
                formattedDelta: formatDecimalDelta(raw: item.rawDelta, decimals: decimals),
                isPositive: item.isPositive,
                isUnverified: !isVerified,
                contractAddress: item.contractAddress,
                tokenInfo: remoteInfo
            )
        }
    }

    private static func formatDecimalDelta(raw: String, decimals: Int) -> String {
        guard let dec = Decimal(string: raw) else { return raw }
        let sign = dec >= 0 ? "+" : "-"
        let absDec = abs(dec)
        let humanVal = absDec / pow(Decimal(10), decimals)

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 6
        formatter.minimumFractionDigits = 0
        formatter.usesGroupingSeparator = true

        let numStr = formatter.string(from: humanVal as NSDecimalNumber) ?? "\(humanVal)"
        return "\(sign)\(numStr)"
    }
}

