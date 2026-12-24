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
}

