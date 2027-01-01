import Foundation

/// 纯只读链上元数据查询结果
struct FetchedTokenMetadata {
    let address: String
    let symbol: String
    let name: String
    let decimals: Int
}

extension DatastoreManager {
    /// 按需检查代币是否存在；若不存在，则通过公共 RPC 实时查询元数据并自动存入 store.json
    func ensureTokenExists(_ chainId: Int, contractAddress: String, rpcURL: String) async {
        let cleanAddr = contractAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanAddr.hasPrefix("0x"), cleanAddr.count == 42 else { return }

        // 1. 若本地代币列表已存在，直接跳过
        if getToken(chainId, byAddress: cleanAddr) != nil {
            return
        }

        // 2. 异步拉取元数据并持久化入库
        Task {
            guard let meta = await fetchTokenMetadata(contractAddress: cleanAddr, rpcURL: rpcURL) else { return }

            await MainActor.run {
                // 双重校验防并发重复写入
                guard self.getToken(chainId, byAddress: cleanAddr) == nil else { return }
                let newToken = ERC20Token(
                    chainId: chainId,
                    contractAddress: cleanAddr,
                    symbol: meta.symbol,
                    name: meta.name,
                    decimals: meta.decimals
                )
                try? self.addToken(newToken)
            }
        }
    }
    
    /// 纯只读：根据合约地址从链上查询 symbol、name 与 decimals（不直接写入本地存储）
    func fetchTokenMetadata(contractAddress: String, rpcURL: String) async -> FetchedTokenMetadata? {
        let cleanAddr = contractAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanAddr.hasPrefix("0x"), cleanAddr.count == 42 else { return nil }

        let result = await EthSignerBridge.fetchTokenInfo(rpcURL: rpcURL, tokenAddress: cleanAddr)
        guard case .success(let info) = result,
              !info.symbol.isEmpty || !info.name.isEmpty else {
            return nil
        }
        let finalSymbol = info.symbol.isEmpty
            ? "\(cleanAddr.prefix(6))...\(cleanAddr.suffix(4))"
            : info.symbol
        let finalName = info.name.isEmpty ? finalSymbol : info.name
        let finalDecimals = info.decimals > 0 ? Int(info.decimals) : 18
        return FetchedTokenMetadata(address: contractAddress,symbol: finalSymbol, name: finalName, decimals: finalDecimals)
    }
    
    /// 1. 单独刷新当前链下指定账户的原生主币余额（写入零地址缓存）
    @MainActor
    func refreshNativeBalance(chain: ChainConfig, owner: String) async {
        let cleanOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanOwner.isEmpty, !chain.rpcURL.isEmpty else { return }

        do {
            let rawWei = try await EthSignerBridge.getETHBalance(rpcURL: chain.rpcURL, owner: cleanOwner).get()
            let formatted = Self.formatRawBalance(rawWei, decimals: 18)
            let info = TokenBalanceInfo(balance: formatted, usdValue: "")
            
            let scopeKey = "\(chain.chainId)_\(cleanOwner.lowercased())"
            balanceCache[scopeKey, default: [:]][Self.nativeTokenAddress] = info
        } catch {
            print("[DatastoreManager] refreshNativeBalance failed: \(error.localizedDescription)")
        }
    }
    
    /// 2. 单独批量刷新当前链下指定账户的所有 ERC-20 代币余额
    @MainActor
    func refreshERC20Balances(chain: ChainConfig, owner: String) async {
        let cleanOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let chainTokens = erc20Tokens.filter { $0.chainId == chain.chainId && $0.type != .native }
        guard !cleanOwner.isEmpty, !chain.rpcURL.isEmpty, !chainTokens.isEmpty else { return }

        do {
            let addresses = chainTokens.map { $0.contractAddress }
            let rawBalances = try await EthSignerBridge.batchGetBalances(rpcURL: chain.rpcURL, owner: cleanOwner, tokens: addresses).get()
            guard rawBalances.count == chainTokens.count else { return }

            let scopeKey = "\(chain.chainId)_\(cleanOwner.lowercased())"
            for (index, token) in chainTokens.enumerated() {
                let formatted = Self.formatRawBalance(rawBalances[index], decimals: token.decimals)
                let info = TokenBalanceInfo(balance: formatted, usdValue: "")
                balanceCache[scopeKey, default: [:]][token.contractAddress.lowercased()] = info
            }
        } catch {
            print("[DatastoreManager] refreshERC20Balances failed: \(error.localizedDescription)")
        }
    }

    /// 使用 Decimal 将最小单位十进制整数字符串精确转换为可读小数字符串（避免 Double 大数精度丢失）
    private static func formatRawBalance(_ rawWei: String, decimals: Int) -> String {
        guard let rawDecimal = Decimal(string: rawWei), rawDecimal > 0 else {
            return "0.00"
        }

        let divisor = pow(Decimal(10), max(0, decimals))
        let value = rawDecimal / divisor
        
        //set digits count
        var digitsCount = 6
        if value >= 1000 {
            digitsCount = 2
        } else if value >= 10 {
            digitsCount = 4
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "" // 不加千分位逗号，方便直接展示或参与数值解析
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digitsCount
        formatter.roundingMode = .down

        return formatter.string(from: value as NSDecimalNumber) ?? "0.00"
    }

}

