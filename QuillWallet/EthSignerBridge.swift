import Foundation

enum EthSignerBridge {
    /// 1. 离线推导以太坊公钥地址
    static func deriveAddress(from privateKey: String) -> String {
        return privateKey.withCString { cPriv in
            guard let cRes = DeriveAddress(UnsafeMutablePointer(mutating: cPriv)) else { return "" }
            defer { FreeCString(cRes) }
            return String(cString: cRes)
        }
    }

    /// 2. 异步查询 Nonce
    static func getNonce(rpcURL: String, address: String) async -> Result<UInt64, Error> {
        let payload: [String: Any] = ["rpcUrl": rpcURL, "address": address]
        return await callGoJSON(payload) { cReq in
            GetNonce(cReq)
        }.flatMap { str in
            if let nonce = UInt64(str) { return .success(nonce) }
            return .failure(makeError(str))
        }
    }

    /// 3. 异步估算 GasLimit 与实时费用
    static func estimateGasAndFee(
        rpcURL: String,
        from: String,
        to: String,
        valueHex: String,
        dataHex: String
    ) async -> Result<[String: Any], Error> {
        let payload: [String: Any] = [
            "rpcUrl": rpcURL,
            "from": from,
            "to": to,
            "valueHex": valueHex,
            "dataHex": dataHex
        ]
        return await callGoJSON(payload) { cReq in
            EstimateGasAndFee(cReq)
        }.flatMap { jsonStr in
            guard let data = jsonStr.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .failure(makeError(jsonStr))
            }
            return .success(dict)
        }
    }
    
    // personal sign
    static func personalSign(privateKey: String, rawParamsJSON: String) -> Result<String, Error> {
        // 浏览器发来的 personal_sign 参数格式通常为 ["0x消息十六进制", "0x用户地址"]
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
              let messageHex = arr.first else {
            return .failure(makeError("无法解析 personal_sign 参数"))
        }

        let output: String = privateKey.withCString { cPriv in
            messageHex.withCString { cMsg in
                guard let cRes = PersonalSign(
                    UnsafeMutablePointer(mutating: cPriv),
                    UnsafeMutablePointer(mutating: cMsg)
                ) else { return "ERROR: 返回空" }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }
        }

        if output.hasPrefix("ERROR:") {
            return .failure(makeError(output))
        }
        return .success(output)
    }


    /// 4. 纯离线交易签名（返回 0x 开头的 Raw Transaction）
    static func signTxOffline(privateKey: String, txDict: [String: Any]) async -> Result<String, Error> {
        guard let txData = try? JSONSerialization.data(withJSONObject: txDict),
              let txJSON = String(data: txData, encoding: .utf8) else {
            return .failure(makeError("交易参数序列化失败"))
        }

        return await runInBackground {
            privateKey.withCString { cPriv in
                txJSON.withCString { cTx in
                    guard let cRes = SignTxOffline(
                        UnsafeMutablePointer(mutating: cPriv),
                        UnsafeMutablePointer(mutating: cTx)
                    ) else { return "ERROR: 签名返回空" }
                    defer { FreeCString(cRes) }
                    return String(cString: cRes)
                }
            }
        }
    }

    /// 5. 广播已签名交易（返回 0x 交易哈希）
    static func broadcastRawTx(rpcURL: String, rawTxHex: String) async -> Result<String, Error> {
        let payload: [String: Any] = ["rpcUrl": rpcURL, "rawTxHex": rawTxHex]
        return await callGoJSON(payload) { cReq in
            BroadcastRawTx(cReq)
        }
    }

    // =========================================================================
    // 6. 完整业务编排示例：把浏览器传来的 eth_sendTransaction 参数数组走完四步流水线
    // =========================================================================
    static func executeFullTransactionFlow(
        privateKey: String,
        fromAddress: String,
        rpcURL: String,
        chainID: Int64,
        rawParamsJSON: String
    ) async -> Result<String, Error> {
        // 解析浏览器发来的 [{"to": "0x...", "value": "0x...", "data": "0x...", "gas": "0x..."}]
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let txParam = arr.first else {
            return .failure(makeError("无法解析浏览器交易参数"))
        }

        let toAddr = txParam["to"] as? String ?? ""
        let valueHex = txParam["value"] as? String ?? "0x0"
        let dataHex = txParam["data"] as? String ?? "0x"

        // 第一步：查询最新 Nonce
        let nonceResult = await getNonce(rpcURL: rpcURL, address: fromAddress)
        guard case .success(let nonce) = nonceResult else {
            print("Nonce 查询失败，具体错误: \(nonceResult)")
            return .failure(nonceResult.failureError ?? makeError("Nonce 查询失败"))
        }

        // 第二步：估算 GasLimit 与实时费率
        let feeResult = await estimateGasAndFee(rpcURL: rpcURL, from: fromAddress, to: toAddr, valueHex: valueHex, dataHex: dataHex)
        guard case .success(let feeDict) = feeResult else {
            print("Gas 估算失败，具体错误: \(feeResult)")
            return .failure(feeResult.failureError ?? makeError("Gas 估算失败"))
        }

        // gas fee
        var maxFeePerGasWei   = feeDict["maxFeePerGasWei"] as? String ?? "2000000000"
        var maxPriorityFeeWei = feeDict["maxPriorityFeeWei"] as? String ?? "1500000000"
        if let hex = txParam["maxFeePerGas"] as? String {
            maxFeePerGasWei = hexToDecimalString(hex)
        }
        if let hex = txParam["maxPriorityFeePerGas"] as? String {
            maxPriorityFeeWei = hexToDecimalString(hex)
        }
        
        // 将十六进制 value 转成十进制 Wei 字符串（支持大整数）
        let valueWeiDecimal = hexToDecimalString(valueHex)
        let clientGasLimit = hexToUInt64(txParam["gas"] as? String ?? "")
        let finalGasLimit = clientGasLimit > 0 ? clientGasLimit : (feeDict["gasLimit"] as? UInt64 ?? 150000)

        let fullTxDict: [String: Any] = [
            "chainId": chainID,
            "nonce": nonce,
            "to": toAddr,
            "valueWei": valueWeiDecimal,
            "gasLimit": finalGasLimit,
            "maxFeePerGasWei": maxFeePerGasWei,
            "maxPriorityFeeWei": maxPriorityFeeWei,
            "dataHex": dataHex
        ]

        // 第三步：纯离线签名（唯一接触私钥的一步）
        let signResult = await signTxOffline(privateKey: privateKey, txDict: fullTxDict)
        guard case .success(let rawTxHex) = signResult else {
            return .failure(signResult.failureError ?? makeError("离线签名失败"))
        }

        // 第四步：广播上链并获取真实 TxHash
        return await broadcastRawTx(rpcURL: rpcURL, rawTxHex: rawTxHex)
    }
    
    // 
    static func signTypedDataV4(privateKey: String, rawParamsJSON: String) -> Result<String, Error> {
        // 浏览器发来的参数数组第二个元素才是 EIP-712 JSON 字符串：["0x地址", "{...}"]
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
              arr.count >= 2,
              let typedDataStr = arr[1] as? String else {
            return .failure(makeError("无法解析 eth_signTypedData_v4 参数"))
        }

        let output: String = privateKey.withCString { cPriv in
            typedDataStr.withCString { cTyped in
                guard let cRes = SignTypedDataV4(
                    UnsafeMutablePointer(mutating: cPriv),
                    UnsafeMutablePointer(mutating: cTyped)
                ) else { return "ERROR: 返回空" }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }
        }

        if output.hasPrefix("ERROR:") {
            return .failure(makeError(output))
        }
        return .success(output)
    }


    // --- 内部通用扁平 FFI 调用辅助方法 ---

    private static func callGoJSON(
        _ payload: [String: Any],
        cFunc: @escaping (UnsafeMutablePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
    ) async -> Result<String, Error> {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonStr = String(data: jsonData, encoding: .utf8) else {
            return .failure(makeError("请求参数编码失败"))
        }

        return await runInBackground {
            jsonStr.withCString { cReq in
                guard let cRes = cFunc(UnsafeMutablePointer(mutating: cReq)) else {
                    return "ERROR: 底层返回空指针"
                }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }
        }
    }

    private static func runInBackground(_ block: @escaping () -> String) async -> Result<String, Error> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let output = block()
                if output.hasPrefix("ERROR:") {
                    continuation.resume(returning: .failure(makeError(output)))
                } else {
                    continuation.resume(returning: .success(output))
                }
            }
        }
    }

    private static func makeError(_ msg: String) -> NSError {
        NSError(domain: "EthSigner", code: -1, userInfo: [NSLocalizedDescriptionKey: msg])
    }

    private static func hexToUInt64(_ hex: String) -> UInt64 {
        let clean = hex.replacingOccurrences(of: "0x", with: "")
        return UInt64(clean, radix: 16) ?? 0
    }

    /// 简易十六进制转十进制字符串（支持超过 UInt64 上限的 ETH Wei 金额）
    private static func hexToDecimalString(_ hex: String) -> String {
        let clean = hex.replacingOccurrences(of: "0x", with: "").lowercased()
        guard !clean.isEmpty, clean != "0" else { return "0" }
        var digits: [UInt8] = [0]
        for char in clean {
            guard let nibble = UInt8(String(char), radix: 16) else { continue }
            var carry = nibble
            for i in 0..<digits.count {
                let val = UInt16(digits[i]) * 16 + UInt16(carry)
                digits[i] = UInt8(val % 10)
                carry = UInt8(val / 10)
            }
            while carry > 0 {
                digits.append(carry % 10)
                carry /= 10
            }
        }
        return digits.reversed().map(String.init).joined()
    }
}

private extension Result {
    var failureError: Failure? {
        if case .failure(let err) = self { return err }
        return nil
    }
}

// 追加到 EthSignerBridge.swift 中

struct EnvelopeResult {
    let masterKeyHex: String  // 64 位十六进制字符串（对应 32 字节主密钥）
    let keystoreJSON: String  // 可直接写入 key.bin 的标准以太坊 Keystore JSON
}

extension EthSignerBridge {
    
    /// 异步生成 32 字节信封主密钥及其对应的加密 Keystore JSON
    static func createEnvelope(password: String) async -> Result<EnvelopeResult, Error> {
        return await Task.detached(priority: .userInitiated) {
            let output: String = password.withCString { cPass in
                guard let cRes = CreateEnvelopeFFI(UnsafeMutablePointer(mutating: cPass)) else {
                    return "ERROR: FFI 返回空指针"
                }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }

            if output.hasPrefix("ERROR:") {
                return .failure(makeError(output))
            }

            guard let data = output.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String],
                  let masterKey = dict["masterKeyHex"],
                  let ksJSON = dict["keystoreJSON"] else {
                return .failure(makeError("无法解析生成的信封 JSON 数据"))
            }

            return .success(EnvelopeResult(masterKeyHex: masterKey, keystoreJSON: ksJSON))
        }.value
    }

    /// 异步解封 key.bin 中的 Keystore JSON，还原出 32 字节主密钥（64 位十六进制）
    static func unlockEnvelope(keystoreJSON: String, password: String) async -> Result<String, Error> {
        return await Task.detached(priority: .userInitiated) {
            let output: String = keystoreJSON.withCString { cKS in
                password.withCString { cPass in
                    guard let cRes = UnlockEnvelopeFFI(
                        UnsafeMutablePointer(mutating: cKS),
                        UnsafeMutablePointer(mutating: cPass)
                    ) else {
                        return "ERROR: FFI 返回空指针"
                    }
                    defer { FreeCString(cRes) }
                    return String(cString: cRes)
                }
            }

            if output.hasPrefix("ERROR:") {
                return .failure(makeError(output))
            }
            return .success(output)
        }.value
    }
    
    /// 使用密码封装32位密钥
    static func wrapEnvelope(masterKeyHex: String, newPassword: String) async -> Result<String, Error> {
        return await Task.detached(priority: .userInitiated) {
            let output: String = masterKeyHex.withCString { cKey in
                newPassword.withCString { cPass in
                    guard let cRes = WrapEnvelopeFFI(
                        UnsafeMutablePointer(mutating: cKey),
                        UnsafeMutablePointer(mutating: cPass)
                    ) else { return "ERROR: 返回空" }
                    defer { FreeCString(cRes) }
                    return String(cString: cRes)
                }
            }
            if output.hasPrefix("ERROR:") { return .failure(makeError(output)) }
            return .success(output)
        }.value
    }

    
    /// 使用 32 字节主密钥（64 位十六进制）加密明文 JSON 字符串，返回可直接写入 data.bin 的 Base64 密文
    static func encryptData(masterKeyHex: String, plaintext: String) -> Result<String, Error> {
        let output: String = masterKeyHex.withCString { cKey in
            plaintext.withCString { cPlain in
                guard let cRes = EncryptDataFFI(
                    UnsafeMutablePointer(mutating: cKey),
                    UnsafeMutablePointer(mutating: cPlain)
                ) else {
                    return "ERROR: FFI 返回空指针"
                }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }
        }

        if output.hasPrefix("ERROR:") {
            return .failure(makeError(output))
        }
        return .success(output)
    }
    
    /// 使用 32 字节主密钥（64 位十六进制）解密 data.bin 中的 Base64 密文，还原明文 JSON 字符串
    static func decryptData(masterKeyHex: String, cipherBase64: String) -> Result<String, Error> {
        let output: String = masterKeyHex.withCString { cKey in
            cipherBase64.withCString { cCipher in
                guard let cRes = DecryptDataFFI(
                    UnsafeMutablePointer(mutating: cKey),
                    UnsafeMutablePointer(mutating: cCipher)
                ) else {
                    return "ERROR: FFI 返回空指针"
                }
                defer { FreeCString(cRes) }
                return String(cString: cRes)
            }
        }

        if output.hasPrefix("ERROR:") {
            return .failure(makeError(output))
        }
        return .success(output)
    }
}

/// Simulaton and tokens

struct BridgeTokenInfo: Codable {
    let symbol: String
    let name: String
    let decimals: Int64
}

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

private struct BridgeEnvelope<T: Decodable>: Decodable {
    let data: T?
    let error: String?
}

extension EthSignerBridge {

    /// 1. 查询单个代币/NFT 信息（统一返回 Result<BridgeTokenInfo, Error>）
    static func fetchTokenInfo(rpcURL: String, tokenAddress: String) async -> Result<BridgeTokenInfo, Error> {
        return await Task.detached(priority: .userInitiated) {
            guard let cStr = rpcURL.withCString({ cURL in
                tokenAddress.withCString { cAddr in
                    FetchTokenInfoCGO(UnsafeMutablePointer(mutating: cURL), UnsafeMutablePointer(mutating: cAddr))
                }
            }) else {
                return .failure(makeBridgeError("CGO returned nil"))
            }
            defer { FreeCString(cStr) } // 若你的内存释放函数名为 free()，请替换为 free(cStr)

            return decodeEnvelopeResult(String(cString: cStr), as: BridgeTokenInfo.self)
        }.value
    }

    /// 2. 批量查询多个代币/NFT 信息（统一返回 Result<[BridgeTokenInfo], Error>）
    static func fetchTokenInfoBatch(rpcURL: String, tokenAddresses: [String]) async -> Result<[BridgeTokenInfo], Error> {
        if tokenAddresses.isEmpty { return .success([]) }

        guard let reqData = try? JSONEncoder().encode(tokenAddresses),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeBridgeError("Failed to encode tokenAddresses"))
        }

        return await Task.detached(priority: .userInitiated) {
            guard let cStr = rpcURL.withCString({ cURL in
                reqJSON.withCString { cAddrs in
                    FetchTokenInfoBatchCGO(UnsafeMutablePointer(mutating: cURL), UnsafeMutablePointer(mutating: cAddrs))
                }
            }) else {
                return .failure(makeBridgeError("CGO returned nil"))
            }
            defer { FreeCString(cStr) } // 若你的内存释放函数名为 free()，请替换为 free(cStr)

            return decodeEnvelopeResult(String(cString: cStr), as: [BridgeTokenInfo].self)
        }.value
    }

    /// 3. 执行交易仿真（统一返回 Result<SimulateTxResult, Error>）
    static func simulateV1(request: SimulateTxRequest) async -> Result<SimulateTxResult, Error> {
        guard let reqData = try? JSONEncoder().encode(request),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeBridgeError("Failed to encode SimulateTxRequest"))
        }

        return await Task.detached(priority: .userInitiated) {
            guard let cStr = reqJSON.withCString({ cReq in
                SimulateV1(UnsafeMutablePointer(mutating: cReq))
            }) else {
                return .failure(makeBridgeError("CGO returned nil"))
            }
            defer { FreeCString(cStr) } // 若你的内存释放函数名为 free()，请替换为 free(cStr)

            let jsonString = String(cString: cStr)
            
            guard let resData = jsonString.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(SimulateTxResult.self, from: resData) else {
                return .failure(makeBridgeError("Failed to decode SimulateTxResult"))
            }
            return .success(decoded)
        }.value
    }
    
    /// 3. 1 执行交易估气（统一返回 Result<SimulateTxResult, Error>）
    static func estimateGas(request: SimulateTxRequest) async -> Result<SimulateTxResult, Error> {
        guard let reqData = try? JSONEncoder().encode(request),
              let reqJSON = String(data: reqData, encoding: .utf8) else {
            return .failure(makeBridgeError("Failed to encode SimulateTxRequest"))
        }

        return await Task.detached(priority: .userInitiated) {
            guard let cStr = reqJSON.withCString({ cReq in
                EstimateGas(UnsafeMutablePointer(mutating: cReq))
            }) else {
                return .failure(makeBridgeError("CGO returned nil"))
            }
            defer { FreeCString(cStr) } // 若你的内存释放函数名为 free()，请替换为 free(cStr)

            let jsonString = String(cString: cStr)
            
            guard let resData = jsonString.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(SimulateTxResult.self, from: resData) else {
                return .failure(makeBridgeError("Failed to decode SimulateTxResult"))
            }
            return .success(decoded)
        }.value
    }

    // - 私有辅助解析方法

    private static func decodeEnvelopeResult<T: Decodable>(_ jsonString: String, as type: T.Type) -> Result<T, Error> {
        guard let rawData = jsonString.data(using: .utf8) else {
            return .failure(makeBridgeError("Invalid UTF-8 string from Go"))
        }
        do {
            let envelope = try JSONDecoder().decode(BridgeEnvelope<T>.self, from: rawData)
            if let errMsg = envelope.error, !errMsg.isEmpty {
                return .failure(makeBridgeError(errMsg))
            }
            guard let result = envelope.data else {
                return .failure(makeBridgeError("Empty data returned from Go"))
            }
            return .success(result)
        } catch {
            return .failure(error)
        }
    }

    private static func makeBridgeError(_ message: String) -> NSError {
        NSError(domain: "EthSignerBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
    }
    
    // 区块头与 FeeHistory 响应模型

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
    
    /// 查询指定区块头信息（如 "latest"）
    static func fetchBlockByNumber(rpcURL: String, block: String = "latest") async throws -> BlockHeaderInfo {
        return try await Task.detached(priority: .userInitiated) {
            guard let cPtr = rpcURL.withCString({ cRPC in
                block.withCString { cBlock in
                    WalletGetBlockByNumber(UnsafeMutablePointer(mutating: cRPC), UnsafeMutablePointer(mutating: cBlock))
                }
            }) else {
                throw NSError(domain: "GoBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: "WalletGetBlockByNumber returned null"])
            }
            defer { FreeCString(cPtr) } // 若你项目里封装了 WalletFreeString(cPtr)，请替换为 WalletFreeString(cPtr)
            
            let jsonString = String(cString: cPtr)
            guard let data = jsonString.data(using: .utf8) else {
                throw NSError(domain: "GoBridge", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid UTF-8 response"])
            }
            
            if let errDict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let errMsg = errDict["error"] as? String {
                throw NSError(domain: "GoBridge", code: -3, userInfo: [NSLocalizedDescriptionKey: errMsg])
            }
            
            return try JSONDecoder().decode(BlockHeaderInfo.self, from: data)
        }.value
    }
    
    /// 查询历史区块费率分布（eth_feeHistory）
    static func fetchFeeHistory(rpcURL: String, blockCount: UInt64, newestBlock: String = "latest", rewardPercentiles: [Double]
    ) async throws -> FeeHistoryResponse {
        let payload = FeeHistoryRequestPayload(
            blockCount: blockCount,
            newestBlock: newestBlock,
            rewardPercentiles: rewardPercentiles
        )
        let payloadData = try JSONEncoder().encode(payload)
        let payloadString = String(data: payloadData, encoding: .utf8) ?? ""

        return try await Task.detached(priority: .userInitiated) {
            guard let cPtr = rpcURL.withCString({ cRPC in
                payloadString.withCString { cParams in
                    WalletGetFeeHistory(UnsafeMutablePointer(mutating: cRPC), UnsafeMutablePointer(mutating: cParams))
                }
            }) else {
                throw NSError(domain: "GoBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: "WalletGetFeeHistory returned null"])
            }
            defer { FreeCString(cPtr) } // 若你项目里封装了 WalletFreeString(cPtr)，请替换为 WalletFreeString(cPtr)

            let jsonString = String(cString: cPtr)
            guard let data = jsonString.data(using: .utf8) else {
                throw NSError(domain: "GoBridge", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid UTF-8 response"])
            }

            if let errDict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let errMsg = errDict["error"] as? String {
                throw NSError(domain: "GoBridge", code: -3, userInfo: [NSLocalizedDescriptionKey: errMsg])
            }

            return try JSONDecoder().decode(FeeHistoryResponse.self, from: data)
        }.value
    }
}

struct BatchBalancesPayload: Encodable {
    let owner: String
    let tokens: [String]
}

struct BatchBalancesResponse: Decodable {
    let balances: [String]?
    let error: String?
}

struct EthBalanceResponse: Decodable {
    let balance: String?
    let error: String?
}

extension EthSignerBridge {
    static func getETHBalance(rpcURL: String, owner: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let cRespPtr = rpcURL.withCString { cRpc in
                owner.withCString { cOwner in
                    GetETHBalance(
                        UnsafeMutablePointer(mutating: cRpc),
                        UnsafeMutablePointer(mutating: cOwner)
                    )
                }
            }
            guard let ptr = cRespPtr else {
                throw NSError(domain: "GoBridge", code: -2, userInfo: [NSLocalizedDescriptionKey: "Cgo 返回空指针"])
            }
            defer { FreeCString(ptr) } // 替换为你 Go 端导出的释放函数名

            let respStr = String(cString: ptr)
            let resp = try JSONDecoder().decode(EthBalanceResponse.self, from: Data(respStr.utf8))
            if let errMsg = resp.error, !errMsg.isEmpty {
                throw NSError(domain: "GoBridge", code: -3, userInfo: [NSLocalizedDescriptionKey: errMsg])
            }
            return resp.balance ?? "0"
        }.value
    }
    
    static func batchGetBalances(
            rpcURL: String,
            owner: String,
            tokens: [String]
    ) async throws -> [String] {
        guard !tokens.isEmpty else { return [] }

        let payload = BatchBalancesPayload(owner: owner, tokens: tokens)
        let payloadData = try JSONEncoder().encode(payload)
        guard let payloadString = String(data: payloadData, encoding: .utf8) else {
            throw NSError(domain: "GoBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: "编码请求失败"])
        }

        return try await Task.detached(priority: .userInitiated) {
            let cRespPtr = rpcURL.withCString { cRpc in
                payloadString.withCString { cPayload in
                    FetchBalancesBatchCGO(
                        UnsafeMutablePointer(mutating: cRpc),
                        UnsafeMutablePointer(mutating: cPayload)
                    )
                }
            }
            guard let ptr = cRespPtr else {
                throw NSError(domain: "GoBridge", code: -2, userInfo: [NSLocalizedDescriptionKey: "Cgo 返回空指针"])
            }
            defer { FreeCString(ptr) } // 替换为你 Go 端导出的内存释放函数名

            let respStr = String(cString: ptr)
            let resp = try JSONDecoder().decode(BatchBalancesResponse.self, from: Data(respStr.utf8))
            if let errMsg = resp.error, !errMsg.isEmpty {
                throw NSError(domain: "GoBridge", code: -3, userInfo: [NSLocalizedDescriptionKey: errMsg])
            }
            return resp.balances ?? []
        }.value
    }
}
