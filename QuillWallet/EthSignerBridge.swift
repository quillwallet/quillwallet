import Foundation

private struct BridgeResponse<T: Decodable>: Decodable {
    let result: T?
    let error: String?
}

struct BlockHeaderInfo: Codable {
    let number: String
    let baseFeePerGas: String?
    let timestamp: String?
    let hash: String?
}

struct FeeHistoryResponse: Codable {
    let oldestBlock: String
    let baseFeePerGas: [String]
    let gasUsedRatio: [Double]?
    let reward: [[String]]?
}

private struct FeeHistoryRequestPayload: Codable {
    let blockCount: UInt64
    let newestBlock: String
    let rewardPercentiles: [Double]
}

enum EthSignerBridge {
    private static func makeError(_ msg: String) -> NSError {
        NSError(domain: "EthSigner", code: -1, userInfo: [NSLocalizedDescriptionKey: msg])
    }
    
    private static func hexToUInt64(_ hex: String) -> UInt64 {
        let clean = hex.replacingOccurrences(of: "0x", with: "")
        return UInt64(clean, radix: 16) ?? 0
    }
    
    /// 通用 Cgo 返回值解析（自动释放 C 内存 + 解包 { result, error } 信封）
    private static func decodeGoResult<T: Decodable>(_ cPtr: UnsafeMutablePointer<CChar>?) -> Result<T, Error> {
        guard let cPtr else {
            return .failure(makeError("Cgo returned null pointer"))
        }
        defer { FreeCString(cPtr) }

        let data = Data(bytes: cPtr, count: strlen(cPtr))
        do {
            let resp = try JSONDecoder().decode(BridgeResponse<T>.self, from: data)
            if let errMsg = resp.error, !errMsg.isEmpty {
                return .failure(makeError(errMsg))
            }
            guard let result = resp.result else {
                return .failure(makeError("Empty result from Go"))
            }
            return .success(result)
        } catch {
            return .failure(error)
        }
    }

    /// 异步查询 Nonce（保持原有调用签名不变，新增可选 tag 参数）
    static func getNonce(rpcURL: String, address: String, tag: String = "pending") async -> Result<UInt64, Error> {
        await Task.detached(priority: .userInitiated) {
            var cURL = Array(rpcURL.utf8CString)
            var cAddr = Array(address.utf8CString)
            var cTag = Array(tag.utf8CString)
            
            let cRes = GetNonceCgo(&cURL, &cAddr, &cTag)
            return decodeGoResult(cRes)
        }.value
    }
    
    /// 查询指定地址的原生代币（ETH）余额，统一返回 Result<String, Error>
    static func getETHBalance(rpcURL: String, owner: String) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            var cRpc = Array(rpcURL.utf8CString)
            var cOwner = Array(owner.utf8CString)

            let cPtr = GetBalanceCgo(&cRpc, &cOwner)
            return decodeGoResult(cPtr)
        }.value
    }
    
    /// 查询指定区块头信息（统一返回 Result<BlockHeaderInfo, Error>）
    static func fetchBlockByNumber(rpcURL: String, block: String = "latest") async -> Result<BlockHeaderInfo, Error> {
        await Task.detached(priority: .userInitiated) {
            var cRPC = Array(rpcURL.utf8CString)
            var cBlock = Array(block.utf8CString)

            let cPtr = GetBlockByNumberCgo(&cRPC, &cBlock)
            return decodeGoResult(cPtr)
        }.value
    }
    
    /// 查询历史区块费率分布（eth_feeHistory，统一返回 Result<FeeHistoryResponse, Error>）
    static func fetchFeeHistory(
        rpcURL: String,
        blockCount: UInt64,
        newestBlock: String = "latest",
        rewardPercentiles: [Double]
    ) async -> Result<FeeHistoryResponse, Error> {
        let payload = FeeHistoryRequestPayload(
            blockCount: blockCount,
            newestBlock: newestBlock,
            rewardPercentiles: rewardPercentiles
        )
        guard let payloadData = try? JSONEncoder().encode(payload),
              let payloadString = String(data: payloadData, encoding: .utf8) else {
            return .failure(makeError("Failed to encode FeeHistoryRequestPayload"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cRPC = Array(rpcURL.utf8CString)
            var cParams = Array(payloadString.utf8CString)

            let cPtr = GetFeeHistoryCgo(&cRPC, &cParams)
            return decodeGoResult(cPtr)
        }.value
    }
    
    // personal sign
    static func signMessage(privateKey: String, rawParamsJSON: String) -> Result<String, Error> {
        // 浏览器发来的 personal_sign 参数格式通常为 ["0x消息十六进制", "0x用户地址"]
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
              let messageHex = arr.first else {
            return .failure(makeError("signMessage: failed to decode params"))
        }

        var cPriv = Array(privateKey.utf8CString)
        var cMsg = Array(messageHex.utf8CString)

        let cRes = SignMessageCgo(&cPriv, &cMsg)
        return decodeGoResult(cRes)
    }
    
    /// 纯离线交易签名（统一使用十六进制格式，直接序列化 txDict 传给 Go）
    static func signTx(privateKey: String, txDict: [String: Any]) async -> Result<String, Error> {
        guard let txData = try? JSONSerialization.data(withJSONObject: txDict),
              let txJSON = String(data: txData, encoding: .utf8) else {
            return .failure(makeError("signTx: failed to encode params"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cPriv = Array(privateKey.utf8CString)
            var cTx = Array(txJSON.utf8CString)

            let cRes = SignTxCgo(&cPriv, &cTx)
            return decodeGoResult(cRes)
        }.value
    }
    
    static func signTypedDataV4(privateKey: String, rawParamsJSON: String) -> Result<String, Error> {
        // 浏览器发来的参数数组第二个元素才是 EIP-712 JSON 字符串：["0x地址", "{...}"]
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
              arr.count >= 2,
              let typedDataStr = arr[1] as? String else {
            return .failure(makeError("signTypedDataV4: failed to decode params"))
        }

        var cPriv = Array(privateKey.utf8CString)
        var cTyped = Array(typedDataStr.utf8CString)

        let cRes = SignTypedV4Cgo(&cPriv, &cTyped)
        return decodeGoResult(cRes)
    }
    
    /// 5. 广播已签名交易（返回 0x 交易哈希）
    static func sendRawTx(rpcURL: String, rawTxHex: String) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            var cURL = Array(rpcURL.utf8CString)
            var cTx = Array(rawTxHex.utf8CString)

            let cRes = SendRawTxCgo(&cURL, &cTx)
            return decodeGoResult(cRes)
        }.value
    }
    
    /// 6.
    /// 完整业务编排：校验完整交易参数 -> 查询 Nonce -> 离线签名 -> 广播上链
    static func sendTransactionFlow(
        privateKey: String,
        fromAddress: String,
        rpcURL: String,
        chainID: Int64,
        rawParamsJSON: String
    ) async -> Result<String, Error> {
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let txParam = arr.first else {
            return .failure(makeError("sendTransaction: failed to decode params"))
        }

        // 校验必填 Gas 与 EIP-1559 费率参数（缺失直接报错，不再重复请求估算）
        let gasHex = (txParam["gas"] as? String) ?? (txParam["gasLimit"] as? String) ?? ""
        let finalGasLimit = hexToUInt64(gasHex)
        guard finalGasLimit > 0 else {
            return .failure(makeError("sendTransaction: missing valid gasLimit"))
        }

        guard let maxFeeHex = txParam["maxFeePerGas"] as? String, !maxFeeHex.isEmpty else {
            return .failure(makeError("sendTransaction: missing maxFeePerGas"))
        }

        guard let priorityFeeHex = txParam["maxPriorityFeePerGas"] as? String, !priorityFeeHex.isEmpty else {
            return .failure(makeError("sendTransaction: missing maxPriorityFeePerGas"))
        }

        let toAddr = txParam["to"] as? String ?? ""
        let valueHex = txParam["value"] as? String ?? "0x0"
        let dataHex = txParam["data"] as? String ?? "0x"

        // 第一步：查询最新 Nonce
        let nonce: UInt64
        switch await getNonce(rpcURL: rpcURL, address: fromAddress) {
        case .success(let value):
            nonce = value
        case .failure(let error):
            return .failure(error)
        }

        // 第二步：组装全十六进制交易字典（与 Go 侧 Tx 结构体字段完全对齐）
        let fullTxDict: [String: Any] = [
            "to": toAddr,
            "value": valueHex,
            "data": dataHex,
            "maxFeePerGas": maxFeeHex,
            "maxPriorityFeePerGas": priorityFeeHex,
            "chainId": chainID,
            "nonce": nonce,
            "gasLimit": finalGasLimit
        ]

        // 第三步：纯离线签名（返回 0x 开头的 Raw Transaction）
        let rawTxHex: String
        switch await signTx(privateKey: privateKey, txDict: fullTxDict) {
        case .success(let signed):
            rawTxHex = signed
        case .failure(let error):
            return .failure(error)
        }

        // 第四步：广播上链并获取真实 TxHash
        return await sendRawTx(rpcURL: rpcURL, rawTxHex: rawTxHex)
    }
}

/// - Simulate & Estimate

struct SimulateTxRequest: Encodable {
    let rpcUrl: String
    let from: String
    let to: String
    let valueHex: String
    let dataHex: String
    let gasHex: String?
}

struct BridgeAssetChangeItem: Codable, Identifiable {
    var id: String { "\(assetType)_\(contractAddress)_\(tokenId ?? "")" }

    let assetType: String       // "ETH" | "ERC20" | "ERC721"
    let contractAddress: String // "ETH" 或 0x 合约地址
    let tokenId: String?        // 仅 ERC721 时有值
    let rawDelta: String        // 带符号最小单位十进制字符串
    let isPositive: Bool
}

struct SimulateTxResult: Codable {
    let status: String          // "success" | "reverted" | "unsupported"
    let revertReason: String?
    let gasUsed: UInt64
    let changes: [BridgeAssetChangeItem]
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        gasUsed = try container.decodeIfPresent(UInt64.self, forKey: .gasUsed) ?? 0
        revertReason = try container.decodeIfPresent(String.self, forKey: .revertReason)
        // 兼容 JSON 中 "changes": null 或缺省的情况，统一转为空数组 []
        changes = try container.decodeIfPresent([BridgeAssetChangeItem].self, forKey: .changes) ?? []
    }
}

extension EthSignerBridge {
    /// 执行交易仿真（统一返回 Result<SimulateTxResult, Error>）
    static func simulateV1(rpcURL: String, request: SimulateTxRequest) async -> Result<SimulateTxResult, Error> {
        guard let reqData = try? JSONEncoder().encode(request),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeError("simulateV1: Failed to encode SimulateTxRequest"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cRpc = Array(rpcURL.utf8CString)
            var cReq = Array(reqJSON.utf8CString)

            let cStr = SimulateV1Cgo(&cRpc, &cReq)
            return decodeGoResult(cStr)
        }.value
    }
    
    /// 执行交易估气（统一返回 Result<SimulateTxResult, Error>）
    static func estimateGas(rpcURL: String, request: SimulateTxRequest) async -> Result<SimulateTxResult, Error> {
        guard let reqData = try? JSONEncoder().encode(request),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeError("estimateGas: Failed to encode SimulateTxRequest"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cRpc = Array(rpcURL.utf8CString)
            var cReq = Array(reqJSON.utf8CString)

            let cStr = EstimateGasCgo(&cRpc, &cReq)
            return decodeGoResult(cStr)
        }.value
    }
}


/// - query & multicall

struct BridgeTokenInfo: Codable {
    let symbol: String
    let name: String
    let decimals: Int64
}

extension EthSignerBridge {
    
    /// 查询单个代币/NFT 信息（统一返回 Result<BridgeTokenInfo, Error>）
    static func fetchTokenInfo(rpcURL: String, tokenAddress: String) async -> Result<BridgeTokenInfo, Error> {
        await Task.detached(priority: .userInitiated) {
            var cURL = Array(rpcURL.utf8CString)
            var cAddr = Array(tokenAddress.utf8CString)

            let cStr = FetchTokenInfoCgo(&cURL, &cAddr)
            return decodeGoResult(cStr)
        }.value
    }
    
    /// 批量查询多个代币/NFT 信息（统一返回 Result<[BridgeTokenInfo], Error>）
    static func fetchTokenInfoBatch(rpcURL: String, tokenAddresses: [String]) async -> Result<[BridgeTokenInfo], Error> {
        if tokenAddresses.isEmpty { return .success([]) }

        guard let reqData = try? JSONEncoder().encode(tokenAddresses),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeError("Failed to encode tokenAddresses"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cURL   = Array(rpcURL.utf8CString)
            var cAddrs = Array(reqJSON.utf8CString)

            let cStr = FetchTokenInfoBatchCgo(&cURL, &cAddrs)
            return decodeGoResult(cStr)
        }.value
    }
    
    /// 批量查询多个 ERC-20 代币余额（统一返回 Result<[String], Error>）
    static func batchGetBalances(
        rpcURL: String,
        owner: String,
        tokens: [String]
    ) async -> Result<[String], Error> {
        guard !tokens.isEmpty else { return .success([]) }

        guard let tokensData = try? JSONEncoder().encode(tokens),
              let tokensJSON = String(data: tokensData, encoding: .utf8) else {
            return .failure(makeError("batchGetBalances: failed to encode tokens"))
        }

        return await Task.detached(priority: .userInitiated) {
            var cRpc    = Array(rpcURL.utf8CString)
            var cOwner  = Array(owner.utf8CString)
            var cTokens = Array(tokensJSON.utf8CString)

            let cPtr = FetchTokenBalanceBatchCgo(&cRpc, &cOwner, &cTokens)
            return decodeGoResult(cPtr)
        }.value
    }
}

//// keystore

struct EnvelopeResult: Decodable {
    let masterKeyHex: String  // 64 位十六进制字符串（对应 32 字节主密钥）
    let keystoreJSON: String  // 可直接写入 key.bin 的标准以太坊 Keystore JSON
}

extension EthSignerBridge {
    /// 1. 离线推导以太坊公钥地址（保持原有对外返回 String 的签名不变，失败时兜底返回空字符串）
    static func deriveAddress(from privateKey: String) -> String {
        var cPriv = Array(privateKey.utf8CString)
        let cRes = DeriveAddressCgo(&cPriv)
        let result: Result<String, Error> = decodeGoResult(cRes)
        return (try? result.get()) ?? ""
    }
    
    /// 异步生成 32 字节信封主密钥及其对应的加密 Keystore JSON
    static func createEnvelope(password: String) async -> Result<EnvelopeResult, Error> {
        await Task.detached(priority: .userInitiated) {
            var cPass = Array(password.utf8CString)
            let cRes = GenerateEnvelopeCgo(&cPass)
            return decodeGoResult(cRes)
        }.value
    }
    
    /// 异步解封 key.bin 中的 Keystore JSON，还原出 32 字节主密钥（64 位十六进制）
    static func unlockEnvelope(keystoreJSON: String, password: String) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            var cKS = Array(keystoreJSON.utf8CString)
            var cPass = Array(password.utf8CString)

            let cRes = UnlockEnvelopeCgo(&cKS, &cPass)
            return decodeGoResult(cRes)
        }.value
    }
    
    /// 使用新密码重新封装 32 字节主密钥，返回更新后的 Keystore JSON 字符串
    static func wrapEnvelope(masterKeyHex: String, newPassword: String) async -> Result<String, Error> {
        await Task.detached(priority: .userInitiated) {
            var cKey = Array(masterKeyHex.utf8CString)
            var cPass = Array(newPassword.utf8CString)

            let cRes = WrapEnvelopeCgo(&cKey, &cPass)
            return decodeGoResult(cRes)
        }.value
    }
    
    /// 使用 32 字节主密钥（64 位十六进制）加密明文 JSON 字符串，返回可直接写入 data.bin 的 Base64 密文
    static func encryptData(masterKeyHex: String, plaintext: String) -> Result<String, Error> {
        var cKey = Array(masterKeyHex.utf8CString)
        var cPlain = Array(plaintext.utf8CString)

        let cRes = EncryptDataCgo(&cKey, &cPlain)
        return decodeGoResult(cRes)
    }
    
    /// 使用 32 字节主密钥（64 位十六进制）解密 data.bin 中的 Base64 密文，还原明文 JSON 字符串
    static func decryptData(masterKeyHex: String, cipherBase64: String) -> Result<String, Error> {
        var cKey = Array(masterKeyHex.utf8CString)
        var cCipher = Array(cipherBase64.utf8CString)

        let cRes = DecryptDataCgo(&cKey, &cCipher)
        return decodeGoResult(cRes)
    }
}
