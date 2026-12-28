import SwiftUI

// ============================================================================
// 2. 专属高安全交易确认页面（模拟物理硬件钱包核对屏幕）
// ============================================================================
struct TransactionConfirmView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    let request: PendingSignRequest
    
    // raw tx copy
    @State private var showRawJSON = false
    @State private var isRawJSONCopied: Bool = false
    
    // callback methods
    var onCancel: (() -> Void)? = nil     // 本地转账点“返回/取消”时的回调
    var onComplete: ((_ txHash: String) -> Void)? = nil

    // main state
    @State private var isEstimatingGas = true // 默认打开页面时处于正在估算状态
    @State private var isSending = false
    @State private var errorMessage: String?
    
    // simulate state
    @State private var txIntent: TxIntent? = nil
    @State private var simulationResult = TxSimulationResult(state: .idle)
    @State private var discoveredTokens: [ERC20Token] = []
    
    // fee edit
    @State private var gasProvider = GasFeeProvider()
    @State private var selectedGasOption: GasFeeOption = .normal
    @State private var editableRawParams: String = ""
    @State private var showGasEditor: Bool = false
    
    // allowance edit
    @State private var showAllowanceEditor: Bool = false

    // 解析后的结构化交易字段
    private var parsedTx: ParsedEthTransaction {
        let source = editableRawParams.isEmpty ? request.rawParams : editableRawParams
            return ParsedEthTransaction.from(rawParamsJSON: source)
    }
    
    // 1. 推荐在 TransactionConfirmView 中定义一个统一的计算属性：
    private var currentRawParams: String {
        editableRawParams.isEmpty ? request.rawParams : editableRawParams
    }
    
    // 校验交易目标链是否与钱包当前激活链一致
    private var isChainMismatched: Bool {
        parsedTx.chainId != datastore.currentChain.chainId
    }
    
    // Tx real network
    private var txChainName: String {
        if let chain =  datastore.getChain(Int(parsedTx.chainId)) {
            return chain.name
        } else {
            return i18n.txUnkownChainFormat(Int(parsedTx.chainId))
        }
    }

    var body: some View {
        ZStack {
            if showGasEditor {
                GasFeeEditorView(
                    isPresented: $showGasEditor, gasProvider: gasProvider, initialOption: selectedGasOption, initialGasLimit: parsedTx.gasLimit
                ) { option, maxFeeGwei, priorityFeeGwei, gasLimit in
                    selectedGasOption = option
                    
                    //update raw json
                    updateTxGasInJSON(maxFeeGwei: maxFeeGwei, priorityFeeGwei: priorityFeeGwei, gasLimit: gasLimit)
                    
                    // save to disc
                    datastore.saveGasPreference(
                        Int(parsedTx.chainId), 
                        tier: option.rawValue,
                        maxFeeGwei: option == .custom ? maxFeeGwei: nil,
                        maxPriorityGwei: option == .custom ? priorityFeeGwei: nil
                    )
                }
                .zIndex(10)
            } else if showAllowanceEditor, case .erc20Approve(_, let symbol, _, let decimals, _, _, _, _, _, _) = txIntent {
                AllowanceEditorOverlayView(
                    tokenSymbol: symbol,
                    decimals: decimals,
                    onSave: { newAmountStr in
                        updateERC20Allowance(newAmountStr: newAmountStr, decimals: decimals)
                    },
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showAllowanceEditor = false
                        }
                    }
                )
                .zIndex(10)
            }
            signContentView.zIndex(1)
        }
        // 执行仿真
        .task(id: "\(request.id)_\(datastore.currentChain.chainId)") {
            guard !isChainMismatched else {
                simulationResult = TxSimulationResult(state: .idle)
                return
            }
            guard let data = currentRawParams.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let tx = arr.first else {
                return
            }
            
            // get gas preference
            if let preference = datastore.getGasPreference(Int(parsedTx.chainId)) {
                self.selectedGasOption = GasFeeOption.fromKey(preference.selectedTier ?? "normal")
            }
            
            // intent
            let intent = await TxIntentInterpreter.interpret(tx: parsedTx, rpcURL: server.currentChain.rpcURL)
            self.txIntent = intent
            
            // set false at last when all is ok.
            isEstimatingGas = true
            let chainId = Int(parsedTx.chainId)
            
            // do simulate
            simulationResult.state = .loading
            simulationResult = await TxIntentInterpreter.simulateContractCall(
                from: server.walletAddress,
                to: parsedTx.toAddress,
                valueHex: (tx["value"] as? String) ?? "0x0",
                dataHex: parsedTx.rawDataHex,
                chainId: Int(parsedTx.chainId),
                rpcURL: server.currentChain.rpcURL
            )
            
            // evm error
            if simulationResult.state == .reverted {
                errorMessage = simulationResult.revertReason ?? i18n.txSimulateRevert
                return
            }
            // network / rpc error
            if simulationResult.state == .failure {
                errorMessage = simulationResult.errorMessage ?? i18n.txSimulateFailure
                return
            }
            
            // extract unverified tokens
            self.discoveredTokens = collectUnverifiedTokens(
                intent: intent, chainId: chainId, changes: simulationResult.changes
            )
            
            // fetch gas fee
            do {
                try await gasProvider.fetch(chainId, rpcURL: datastore.currentChain.rpcURL)
            } catch {
                print("[GasFeeProvider] fetch failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                return
            }
            
            // all is ok
            let gasTier = gasProvider.getGas(selectedGasOption)
            let maxFeePerGas = gasTier.maxFeeGwei
            let maxPriorityFeePerGas = gasTier.priorityFeeGwei
            let gasLimit = simulationResult.gasUsed
            
            // update raw json & stop estimating
            updateTxGasInJSON(maxFeeGwei: maxFeePerGas, priorityFeeGwei: maxPriorityFeePerGas, gasLimit: gasLimit)
            isEstimatingGas = false
        }
        .onChange(of: editableRawParams) { _, newParams in
            guard !newParams.isEmpty else { return }
            Task {
                let updatedTx = ParsedEthTransaction.from(rawParamsJSON: newParams)
                let updatedIntent = await TxIntentInterpreter.interpret(
                    tx: updatedTx,
                    rpcURL: server.currentChain.rpcURL
                )
                self.txIntent = updatedIntent
            }
        }
    }
        
    private var signContentView: some View {
        VStack(spacing: 0) {
            // 1. 顶部高安全警戒栏
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.right.circle.fill")
                    .foregroundColor(.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(i18n.txPageTitle)
                        .font(.subheadline)
                        .fontWeight(.bold)
                    Text(i18n.txSourceFormat(cleanDomain(request.origin), server.currentChain.name))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                // 允许切换查看原始 JSON
                Button(showRawJSON ? i18n.txCardView : i18n.txShowRawJson) {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showRawJSON.toggle()
                    }
                }
                .font(.caption2)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.12))

            Divider()

            // 2. 核心交易详情核对区
            ScrollView {
                if showRawJSON {
                    VStack(alignment: .leading, spacing: 6) {
                        rawJsonCopyCard
                    }
                    .padding(10)
                    .background(Color.secondary.opacity(0.06))
                    .cornerRadius(8)
                } else {
                    VStack(spacing: 14) {
                        if isChainMismatched {
                            chainMismatchBanner
                        }
                        
                        // A. 资金变动醒目卡片
                        TxIntentView(
                            intent: txIntent,
                            simulationResult: simulationResult,
                            onEditAllowance: {
                                 withAnimation(.easeInOut(duration: 0.15)) {
                                     showAllowanceEditor = true
                                 }
                            }
                        )
                        
                        // A.B Show unverified tokens
                        DiscoveredTokensDrawer(
                            tokens: discoveredTokens
                        )
                        
                        // Show Tx real Network
                        VStack(spacing: 10) {
                            DetailRowView(title: i18n.txNetwork, value: txChainName, isMonospaced: true)
                        }
                        .padding(12)
                        .background(Color.secondary.opacity(0.05))
                        .cornerRadius(10)

                        // B. 关键地址与费用核对明细表
                        txDetailSection
                    }
                    .padding(16)
                }

                if let err = errorMessage {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "xmark.octagon.fill")
                            .foregroundColor(.red)
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }.scrollIndicators(.hidden)

            Divider()

            // 3. 底部明确双按钮操作栏（防误触设计）
            HStack(spacing: 12) {
                Button(i18n.txRejectConfirm) {
                    handleReject()
                }
                .frame(maxWidth: .infinity)
                .controlSize(.large)
                .disabled(isSending)

                Button(action: signAndBroadcast) {
                    if isSending {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text(i18n.txSummitting)
                        }
                        .frame(maxWidth: .infinity)
                    } else if isEstimatingGas {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(i18n.txEstimating)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Label(i18n.txSummitConfirm, systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor) // 使用醒目的琥珀橙色区分普通连接操作
                .controlSize(.large)
                .disabled(isChainMismatched || isSending || isEstimatingGas)
            }
            .padding(16)
        }
    }
    
    // 独立的收集与去重方法：
    private func collectUnverifiedTokens(intent: TxIntent, chainId: Int, changes: [FormattedAssetChange] ) -> [ERC20Token] {
        var unverifiedTokens = extractUnverifiedTokensFromChanges(chainId: chainId, from: changes)
        if let token = extractUnverifiedTokenFromContract(chainId: chainId, from: intent),
           !unverifiedTokens.contains(where: {
            $0.contractAddress.lowercased() == token.contractAddress.lowercased()
        }) {
            unverifiedTokens.append(token)
        }
        return unverifiedTokens
    }
    
    // from intent
    private func extractUnverifiedTokenFromContract(chainId: Int, from intent: TxIntent) -> ERC20Token? {
        switch intent {
        case .erc20Transfer(let contract, let symbol, let name, let type, let decimals, _, _, _, let isKnown) where !isKnown && symbol != "UNKNOWN":
            return ERC20Token(chainId: chainId, contractAddress: contract, symbol: symbol, name: name, decimals: decimals, type: type)
        case .erc20Approve(let contract, let symbol, let name, let decimals, _, _, _, _, _, let isKnown) where !isKnown && symbol != "UNKNOWN":
            return ERC20Token(chainId: chainId, contractAddress: contract, symbol: symbol, name: name, decimals: decimals, type: decimals == 0 ? .erc721 : .erc20)
        default:
            return nil
        }
    }

    // from changes
    private func extractUnverifiedTokensFromChanges(chainId: Int, from changes: [FormattedAssetChange]) -> [ERC20Token] {
        var seen = Set<String>()
        var extracted: [ERC20Token] = []

        for item in changes where item.isUnverified {
            let lowerAddr = item.contractAddress.lowercased()
            guard !lowerAddr.isEmpty, !seen.contains(lowerAddr) else { continue }
            seen.insert(lowerAddr)

            let symbol = item.tokenInfo?.symbol.isEmpty == false
                ? item.tokenInfo!.symbol
                : "\(item.contractAddress.prefix(6))...\(item.contractAddress.suffix(4))"
            let name = item.tokenInfo?.name.isEmpty == false ? item.tokenInfo!.name : symbol
            let decimals = Int(item.tokenInfo?.decimals ?? 18)

            let token = ERC20Token(
                chainId: chainId,
                contractAddress: item.contractAddress,
                symbol: symbol,
                name: name,
                decimals: decimals,
                type: decimals == 0 ? .erc721 : .erc20
            )
            extracted.append(token)
        }
        return extracted
    }
    
    private func handleReject() {
        onCancel?()
    }
    
    private func handleComplete(txHash: String) {
        onComplete?(txHash)
    }
    
    private func updateTxGasInJSON(maxFeeGwei: Double, priorityFeeGwei: Double, gasLimit: UInt64) {
        let source = editableRawParams.isEmpty ? request.rawParams : editableRawParams
        guard let data = source.data(using: .utf8),
              var arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !arr.isEmpty else { return }

        let maxWei = UInt64(maxFeeGwei * 1_000_000_000)
        let prioWei = UInt64(priorityFeeGwei * 1_000_000_000)

        arr[0]["maxFeePerGas"] = "0x" + String(maxWei, radix: 16)
        arr[0]["maxPriorityFeePerGas"] = "0x" + String(prioWei, radix: 16)
        arr[0]["gas"] = "0x" + String(gasLimit, radix: 16)

        if let updatedData = try? JSONSerialization.data(withJSONObject: arr),
           let updatedStr = String(data: updatedData, encoding: .utf8) {
            editableRawParams = updatedStr
        }
    }
    
    /// 修改 ERC-20 approve 的授权额度并同步更新 editableRawParams
    private func updateERC20Allowance(newAmountStr: String, decimals: Int) {
        let clean = newAmountStr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decVal = Decimal(string: clean), decVal >= 0 else { return }

        // 1. 将十进制金额按 decimals 换算为整数并转为 64 位补零十六进制
        var scaled = decVal * pow(10, decimals)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)

        let hexAmount = decimalTo64Hex(rounded)

        // 2. 从 currentRawParams 中提取原始交易字典，替换 data 的后 64 位
        guard let jsonData = currentRawParams.data(using: .utf8),
              var txArray = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]],
              var txDict = txArray.first,
              let oldData = (txDict["data"] as? String)?.lowercased(),
              oldData.hasPrefix("0x095ea7b3"), oldData.count == 138 else { return }

        // 保留 "0x095ea7b3" (10字符) + spender (64字符) = 前 74 个字符
        let prefix74 = String(oldData.prefix(74))
        txDict["data"] = prefix74 + hexAmount
        txArray[0] = txDict

        if let updatedData = try? JSONSerialization.data(withJSONObject: txArray),
           let updatedJSON = String(data: updatedData, encoding: .utf8) {
            self.editableRawParams = updatedJSON
        }
    }
    
    /// 将任意大小的正整数 Decimal 转换为 64 位左侧补零十六进制字符串（支持超大额，不溢出）
    private func decimalTo64Hex(_ value: Decimal) -> String {
        var current = value
        var hexChars: [Character] = []
        let hexDigits = Array("0123456789abcdef")
        let sixteen = Decimal(16)

        if current == 0 {
            return String(repeating: "0", count: 64)
        }

        while current > 0 {
            var quotient = Decimal()
            var divided = current / sixteen
            NSDecimalRound(&quotient, &divided, 0, .down)
            let remainder = NSDecimalNumber(decimal: current - quotient * sixteen).intValue
            hexChars.append(hexDigits[max(0, min(15, remainder))])
            current = quotient
        }

        let rawHex = String(hexChars.reversed())
        return String(repeating: "0", count: max(0, 64 - rawHex.count)) + rawHex
    }

    private func signAndBroadcast() {
        guard let privKey = server.unlockedPrivateKey, !privKey.isEmpty else {
            errorMessage = i18n.txKeyUnvailableWarn
            return
        }

        server.resetAutoLockTimer()
        isSending = true
        errorMessage = nil

        Task {
            let result = await EthSignerBridge.executeFullTransactionFlow(
                privateKey: privKey,
                fromAddress: server.walletAddress,
                rpcURL: server.currentChain.rpcURL,
                chainID: Int64(server.currentChain.chainId),
                rawParamsJSON: currentRawParams
            )

            await MainActor.run {
                isSending = false
                switch result {
                case .success(let txHash):
                    handleComplete(txHash: txHash)
                case .failure(let err):
                    errorMessage = err.localizedDescription
                }
            }
        }
    }

    private func cleanDomain(_ origin: String) -> String {
        origin.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }
    
    @ViewBuilder
    private var rawJsonCopyCard: some View {
        // 顶部小标题栏 + 一键复制按钮
        HStack {
            Text("JSON Payload")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)

            Spacer()

            Button(action: {
                let formatted = currentRawParams
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(formatted, forType: .string)
                withAnimation { isRawJSONCopied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation { isRawJSONCopied = false }
                }
            }) {
                HStack(spacing: 3) {
                    Image(systemName: isRawJSONCopied ? "checkmark" : "doc.on.doc")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isRawJSONCopied ? .green : .secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(4)
            }
            .buttonStyle(.plain)
        }

        // 原始 JSON 文本展示区
        Text(currentRawParams)
            .font(.system(size: 10, design: .monospaced))
            .foregroundColor(.secondary)
            .textSelection(.enabled) // 顺手开启鼠标局部划词选中复制
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    @ViewBuilder
    private var chainMismatchBanner: some View {
        let targetChain = datastore.chains.first { $0.chainId == parsedTx.chainId }
        let isKnownChain = (targetChain != nil)
        let themeColor: Color = isKnownChain ? .orange : .red

        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Label(i18n.txChainMismatchWarn, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(themeColor)

                if let target = targetChain {
                    Text(i18n.txChainMismatchFormat(target.name, datastore.currentChain.name))
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                } else {
                    Text(i18n.txUnkownChainFormat(Int(parsedTx.chainId)))
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            if let target = targetChain {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        server.switchChain(chainId: target.chainId)
                    }
                }) {
                    Text(i18n.txSwitchChain)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.orange)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(themeColor.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(themeColor.opacity(0.35), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private var txDetailSection: some View {
        VStack(spacing: 10) {
            DetailRowView(title: i18n.txFrom, value: server.shortAddress, isMonospaced: true)
            Divider()
            
            HStack {
                Text(i18n.txEstimateGas)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    
                    if simulationResult.state == .reverted {
                        Text(i18n.txSimulateRevert)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.red)
                    } else if simulationResult.state == .failure || errorMessage != nil && parsedTx.gasLimit == 0 {
                        Text(i18n.txSimulateFailure)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.red)
                    } else {
                        Text(parsedTx.estimatedMaxFeeETH)
                            .font(.system(.caption, design: .monospaced))
                            .fontWeight(.medium)
                    }

                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) { showGasEditor = true }
                    }) {
                        HStack(spacing: 3) {
                            Text(String(format: i18n.txTipFormat, selectedGasOption.name, parsedTx.formattedPriorityFee))
                            Image(systemName: "pencil")
                        }
                        .font(.system(size: 10, design: .default))
                        .foregroundColor(.orange)
                        .monospacedDigit()
                    }
                    .buttonStyle(.borderless)
                }
            }
            
            if parsedTx.isContractCall {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(i18n.txCalldataShort)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(parsedTx.dataPreview)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.05))
        .cornerRadius(10)
    }
}

struct DetailRowView: View {
    let title: String
    let value: String
    var fullCopyValue: String? = nil
    var isMonospaced: Bool = false

    @State private var isCopied = false

    var body: some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()

            Text(value)
                .font(isMonospaced ? .system(.caption, design: .monospaced) : .caption)
                .fontWeight(.medium)

            if let copyVal = fullCopyValue {
                Button(action: { copyToClipboard(copyVal) }) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundColor(isCopied ? .green : .secondary)
                }
                .buttonStyle(.borderless)
                .help(String(format: I18n.shared.txCopyFormat, copyVal))
            }
        }
    }

    private func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation { isCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { isCopied = false }
        }
    }
}

struct DiscoveredTokensDrawer: View {
    let tokens: [ERC20Token]
    @State private var isExpanded: Bool = false

    var body: some View {
        if !tokens.isEmpty {
            VStack(spacing: 0) {
                headerButton

                if isExpanded {
                    Divider()
                    VStack(spacing: 10) {
                        ForEach(tokens) { token in
                            DiscoveredTokenRow(token: token)
                        }
                    }
                    .padding(12)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
    }

    private var headerButton: some View {
        Button(action: {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.caption)
                    .foregroundColor(.accentColor)
                Text(I18n.shared.txFoundTokenFormat(tokens.count))
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                Spacer()
                Text(isExpanded ? I18n.shared.txDrawerCollapse : I18n.shared.txDrawerExpand)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DiscoveredTokenRow: View {
    let token: ERC20Token
    @ObservedObject var datastore = DatastoreManager.shared

    private var alreadyAdded: Bool {
        datastore.getToken(token.chainId, byAddress: token.contractAddress) != nil
    }

    private var isNFT: Bool {
        token.type == .erc721
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(token.symbol)
                        .font(.caption)
                        .fontWeight(.bold)
                    Text(isNFT ? "NFT" : "ERC-20")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(isNFT ? .purple : .secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background((isNFT ? Color.purple : Color.secondary).opacity(0.12))
                        .cornerRadius(4)
                }

                Text(I18n.shared.txTokenInfoFormat(token.name, token.decimals))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                Text(token.contractAddress)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }

            Spacer()

            Button(action: {
                try? datastore.addToken(token)
            }) {
                HStack(spacing: 3) {
                    Image(systemName: alreadyAdded ? "checkmark" : "plus")
                    Text(alreadyAdded ? I18n.shared.txAlreadyAdd : I18n.shared.txAddWhitelists)
                }
                .font(.system(size: 10, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(alreadyAdded)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.05))
        .cornerRadius(8)
    }
}


struct AllowanceEditorOverlayView: View {
    let tokenSymbol: String
    let decimals: Int
    let onSave: (String) -> Void
    let onDismiss: () -> Void

    @State private var amountInput: String = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(I18n.shared.txEditAllowanceFormat(tokenSymbol))
                        .font(.headline)
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Text(I18n.shared.txEditAllowanceHint)
                    .font(.caption2)
                    .foregroundColor(.secondary)

                HStack {
                    TextField(I18n.shared.txEditAllowanceInputHint, text: $amountInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.subheadline, design: .rounded))
                    Text(tokenSymbol)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 10) {
                    Button(I18n.shared.appCancel, action: onDismiss)
                        .frame(maxWidth: .infinity)

                    Button(I18n.shared.appConfirm) {
                        onSave(amountInput)
                        onDismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(Decimal(string: amountInput.trimmingCharacters(in: .whitespaces)) == nil)
                }
                .padding(.top, 4)
            }
            .padding(16)
            .frame(width: 270)
            .background(Color(nsColor: .windowBackgroundColor))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        }
    }
}



struct ParsedEthTransaction {
    // 新增：chain-id
    let chainId: UInt64
    
    let fromAddress: String
    let toAddress: String
    let rawValueHex: String
    let rawDataHex: String
    
    // 新增：从 rawParamsJSON 解析出的 EIP-1559 核心数值
    let gasLimit: UInt64
    let maxFeeGwei: Double
    let priorityFeeGwei: Double
    
    var shortToAddress: String {
        guard toAddress.count >= 12 else { return toAddress.isEmpty ? I18n.shared.txCreateContract : toAddress }
        return "\(toAddress.prefix(8))...\(toAddress.suffix(6))"
    }
    
    var isContractCall: Bool {
        let clean = rawDataHex.replacingOccurrences(of: "0x", with: "")
        return !clean.isEmpty && clean != "0"
    }
    
    var dataPreview: String {
        guard rawDataHex.count > 10 else { return rawDataHex }
        let selector = String(rawDataHex.prefix(10))
        return I18n.shared.txSelectorFormat(selector, rawDataHex.count / 2 - 1)
    }
    
    var ethAmountString: String {
        let clean = rawValueHex.replacingOccurrences(of: "0x", with: "")
        guard !clean.isEmpty, let wei = UInt64(clean, radix: 16), wei > 0 else {
            return "0"
        }
        
        let eth = Double(wei) / 1e18
        return String(format: "%.6f", eth).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)

    }
    
    var hasEthValue: Bool {
        ethAmountString != "0"
    }
    
    // 计算属性：实时估算最高网络费（ETH）
    var estimatedMaxFeeETH: String {
        guard gasLimit > 0, maxFeeGwei > 0 else { return I18n.shared.txEstimating }
        let eth = (Double(gasLimit) * maxFeeGwei) / 1e9
        return String(format: "~%.6f ETH", eth)
    }

    // 计算属性：格式化优先费显示（例如 "0.15 Gwei"）
    var formattedPriorityFee: String {
        guard priorityFeeGwei > 0 else { return "--" }
        return String(format: "%.2f Gwei", priorityFeeGwei)
    }
    
    static func from(rawParamsJSON: String) -> ParsedEthTransaction {
        guard let data = rawParamsJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let tx = arr.first else {
            return ParsedEthTransaction(
                chainId: 0,
                fromAddress: "",
                toAddress: "",
                rawValueHex: "0",
                rawDataHex: "0x",
                gasLimit: 0,
                maxFeeGwei: 0,
                priorityFeeGwei: 0)
        }
        // chain id: hex or decimal or missing
        var chainId: UInt64 = 0
        if let chainStr = tx["chainId"] as? String {
            chainId = hexToUInt64(chainStr)
        } else if let chainNum = tx["chainId"] as? NSNumber {
            chainId = chainNum.uint64Value
        }
        if chainId == 0 {
            chainId = UInt64(DatastoreManager.shared.currentChain.chainId)
        }

        let from = (tx["from"] as? String) ?? ""
        let to = (tx["to"] as? String) ?? ""
        let dataStr = (tx["data"] as? String) ?? "0x"

        // 解析转账金额
        let valHex = (tx["value"] as? String) ?? "0x0"
        let valWei = hexToUInt64(valHex)
        let valETH = String(format: "%.6f", Double(valWei) / 1e18)

        // 解析 gasLimit、maxFeePerGas 和 maxPriorityFeePerGas
        let gasLimit = hexToUInt64((tx["gas"] as? String) ?? (tx["gasLimit"] as? String) ?? "0x0")
        let maxFeeWei = hexToUInt64((tx["maxFeePerGas"] as? String) ?? "0x0")
        let prioFeeWei = hexToUInt64((tx["maxPriorityFeePerGas"] as? String) ?? "0x0")

        return ParsedEthTransaction(
            chainId: chainId,
            fromAddress: from,
            toAddress: to,
            rawValueHex: valETH,
            rawDataHex: dataStr,
            gasLimit: gasLimit,
            maxFeeGwei: Double(maxFeeWei) / 1e9,
            priorityFeeGwei: Double(prioFeeWei) / 1e9
        )
    }

    private static func hexToUInt64(_ hex: String) -> UInt64 {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "0x", with: "")
        return UInt64(clean, radix: 16) ?? 0
    }
}
