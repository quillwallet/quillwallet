import Foundation

/// 费率档位枚举
enum GasFeeOption: String, CaseIterable, Identifiable {
    case normal
    case fast
    case custom

    var id: String { rawValue }
    
    // 界面渲染用的
    var name: String {
        switch self {
        case .normal: return I18n.shared.gasTierNormal
        case .fast: return I18n.shared.gasTierFast
        case .custom: return I18n.shared.gasTierCustom
        }
    }
    
    static func fromKey(_ key: String) -> GasFeeOption {
        switch key {
        case "fast": return .fast
        case "custom": return .custom
        default: return .normal
        }
    }
}

/// 单个档位的纯费率数据（单位为 Gwei）
struct GasFeeRate: Equatable {
    var baseFeeGwei: Double = 0
    var maxFeeGwei: Double = 0
    var priorityFeeGwei: Double = 0
    var tier: Int = 0
}

/// 燃气费数据提供者
final class GasFeeProvider {
    let datastore = DatastoreManager.shared
    
    var baseFeeGwei: Double = 0
    var normal: GasFeeRate = GasFeeRate(tier: 60)
    var fast: GasFeeRate = GasFeeRate(tier: 90)
    var custom: GasFeeRate = GasFeeRate()

    /// 根据指定档位获取对应的费率
    func getGas(_ tier: GasFeeOption) -> GasFeeRate {
        switch tier {
        case .normal: return normal
        case .fast: return fast
        case .custom: return custom
        }
    }
    
    /// 拉取链上数据并填充各档位费率
    func fetch(_ chainId: Int, rpcURL: String) async throws {
        let history = try await EthSignerBridge.fetchFeeHistory(
            rpcURL: rpcURL,
            blockCount: 1,
            newestBlock: "latest",
            rewardPercentiles: [ Double(normal.tier), Double(fast.tier)]
        ).get()

        guard let lastBaseFeeHex = history.baseFeePerGas.last,
              let nextBaseFeeWei = Self.parseHexWei(lastBaseFeeHex),
              nextBaseFeeWei > 0 else {
            throw NSError(domain: "GasFeeProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid baseFeePerGas"])
        }

        let baseGwei = Double(nextBaseFeeWei) / 1e9
        let rewards = history.reward ?? []

        let normalTipWei = Self.averageNonZeroPercentile(rewards: rewards, index: 0)
        var fastTipWei = Self.averageNonZeroPercentile(rewards: rewards, index: 1)
        if fastTipWei < normalTipWei { fastTipWei = normalTipWei }

        let normalTipGwei = Double(normalTipWei) / 1e9
        let fastTipGwei = Double(fastTipWei) / 1e9

        // base
        self.baseFeeGwei = baseGwei
        
        // normal
        self.normal.maxFeeGwei = baseGwei * 1.25 + normalTipGwei
        self.normal.priorityFeeGwei = normalTipGwei
        
        // fast
        self.fast.maxFeeGwei = baseGwei * 1.50 + fastTipGwei
        self.fast.priorityFeeGwei = fastTipGwei
        
        // custom
        if let preference = datastore.getGasPreference(chainId) {
            self.custom.maxFeeGwei = preference.maxFeeGwei ?? self.normal.maxFeeGwei
            self.custom.priorityFeeGwei = preference.maxPriorityGwei ?? self.normal.priorityFeeGwei
        } else {
            self.custom = self.normal
        }
    }
    
    // update custom gas value
    func updateCustomTier(maxFeeGwei: Double, maxPriorityFeeGwei: Double) {
        self.custom.maxFeeGwei = maxFeeGwei
        self.custom.priorityFeeGwei = maxPriorityFeeGwei
    }

    // 私有解析辅助

    private static func parseHexWei(_ hex: String) -> UInt64? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "0x", with: "")
        return UInt64(clean, radix: 16)
    }

    private static func averageNonZeroPercentile(rewards: [[String]], index: Int) -> UInt64 {
        var sum: UInt64 = 0
        var count: UInt64 = 0
        for block in rewards {
            if index < block.count, let val = parseHexWei(block[index]), val > 0 {
                sum &+= val
                count += 1
            }
        }
        return count > 0 ? (sum / count) : 0
    }
}
