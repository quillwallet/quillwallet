import Foundation

extension DatastoreManager {
    
    /// 根据 chainId 查找网络配置（找不到返回 nil）
    func getChain(_ chainId: Int) -> ChainConfig? {
        chains.first { $0.chainId == chainId }
    }

    /// 切换当前激活网络
    func switchChain(to chainId: Int) throws {
        guard let target = chains.first(where: { $0.chainId == chainId }) else {
            throw NSError(
                domain: "NetworkManagement",
                code: 4902,
                userInfo: [NSLocalizedDescriptionKey: "未找到指定的网络配置 (Chain ID: \(chainId))"]
            )
        }
        currentChain = target
        try saveToDisk()
    }

    /// 新增或更新网络配置（若更新的正是当前激活网络，同步刷新 currentChain）
    func upsertChain(_ config: ChainConfig) {
        if let idx = chains.firstIndex(where: { $0.chainId == config.chainId }) {
            let oldSymbol = chains[idx].symbol.uppercased()
            chains[idx] = config
            if currentChain.chainId == config.chainId {
                currentChain = config
            }
            // 若原生代币符号发生变化，同步更新该链下 .native 代币的 symbol
            if oldSymbol != config.symbol,
               let tokenIdx = erc20Tokens.firstIndex(where: { $0.chainId == config.chainId && $0.resolvedType == .native }) {
                erc20Tokens[tokenIdx].symbol = config.symbol
            }
        } else {
            chains.append(config)
            addNativeToken(for: config) // 直接复用辅助方法
        }
        try? saveToDisk()
    }

    /// 删除网络配置（保留至少 1 条；若删除的是当前激活网络则自动顺延切换）
    func deleteChain(chainId: Int) {
        guard chains.count > 1 else { return }
        chains.removeAll { $0.chainId == chainId }
        if currentChain.chainId == chainId, let first = chains.first {
            currentChain = first
        }
        try? saveToDisk()
    }
}

