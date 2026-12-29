import SwiftUI

struct TransactionConfirmView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var datastore = DatastoreManager.shared
    let request: PendingSignRequest

    @State private var showRawJSON = false
    @State private var isRawJSONCopied: Bool = false

    var onCancel: (() -> Void)? = nil
    var onComplete: ((_ txHash: String) -> Void)? = nil

    @State private var isEstimatingGas = true
    @State private var isSending = false
    @State private var errorMessage: String?

    @State private var txIntent: TxIntent? = nil
    @State private var simulationResult = TxSimulationResult(state: .idle)
    @State private var discoveredTokens: [ERC20Token] = []

    @State private var gasProvider = GasFeeProvider()
    @State private var selectedGasOption: GasFeeOption = .normal
    @State private var editableRawParams: String = ""
    @State private var showGasEditor: Bool = false
    @State private var showAllowanceEditor: Bool = false

    private var parsedTx: ParsedEthTransaction {
        let source = editableRawParams.isEmpty ? request.rawParams : editableRawParams
        return ParsedEthTransaction.from(rawParamsJSON: source)
    }

    private var currentRawParams: String {
        editableRawParams.isEmpty ? request.rawParams : editableRawParams
    }

    private var isChainMismatched: Bool {
        parsedTx.chainId != datastore.currentChain.chainId
    }

    private var txChainName: String {
        if let chain = datastore.getChain(Int(parsedTx.chainId)) {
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
                    updateTxGasInJSON(maxFeeGwei: maxFeeGwei, priorityFeeGwei: priorityFeeGwei, gasLimit: gasLimit)
                    datastore.saveGasPreference(
                        Int(parsedTx.chainId),
                        tier: option.rawValue,
                        maxFeeGwei: option == .custom ? maxFeeGwei : nil,
                        maxPriorityGwei: option == .custom ? priorityFeeGwei : nil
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
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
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

            if let preference = datastore.getGasPreference(Int(parsedTx.chainId)) {
                self.selectedGasOption = GasFeeOption.fromKey(preference.selectedTier ?? "normal")
            }

            let intent = await TxIntentInterpreter.interpret(tx: parsedTx, rpcURL: server.currentChain.rpcURL)
            self.txIntent = intent

            isEstimatingGas = true
            let chainId = Int(parsedTx.chainId)

            simulationResult.state = .loading
            simulationResult = await TxIntentInterpreter.simulateContractCall(
                from: server.walletAddress,
                to: parsedTx.toAddress,
                valueHex: (tx["value"] as? String) ?? "0x0",
                dataHex: parsedTx.rawDataHex,
                chainId: Int(parsedTx.chainId),
                rpcURL: server.currentChain.rpcURL
            )

            if simulationResult.state == .reverted {
                errorMessage = simulationResult.revertReason ?? i18n.txSimulateRevert
                return
            }
            if simulationResult.state == .failure {
                errorMessage = simulationResult.errorMessage ?? i18n.txSimulateFailure
                return
            }

            self.discoveredTokens = collectUnverifiedTokens(
                intent: intent, chainId: chainId, changes: simulationResult.changes
            )

            do {
                try await gasProvider.fetch(chainId, rpcURL: datastore.currentChain.rpcURL)
            } catch {
                print("[GasFeeProvider] fetch failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                return
            }

            let gasTier = gasProvider.getGas(selectedGasOption)
            let maxFeePerGas = gasTier.maxFeeGwei
            let maxPriorityFeePerGas = gasTier.priorityFeeGwei
            let gasLimit = simulationResult.gasUsed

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
    
    private var isConfirmDisabled: Bool {
        isChainMismatched || isSending || isEstimatingGas
    }

    private var signContentView: some View {
        VStack(spacing: 0) {
            // 1. 顶部安全核对栏
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(theme.brandAccent)

                VStack(alignment: .leading, spacing: 1) {
                    Text(i18n.txPageTitle)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundStyle(theme.textPrimary)
                    Text(i18n.txSourceFormat(cleanDomain(request.origin), server.currentChain.name))
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showRawJSON.toggle()
                    }
                }) {
                    Text(showRawJSON ? i18n.txCardView : i18n.txShowRawJson)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 7))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 2. 核心交易详情核对区
            ScrollView(showsIndicators: false) {
                if showRawJSON {
                    AdaptiveCard(padding: 12, cornerRadius: 10) {
                        VStack(alignment: .leading, spacing: 8) {
                            rawJsonCopyCard
                        }
                    }
                    .padding(16)
                } else {
                    VStack(spacing: 12) {
                        if isChainMismatched {
                            chainMismatchBanner
                        }

                        TxIntentView(
                            intent: txIntent,
                            simulationResult: simulationResult,
                            onEditAllowance: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    showAllowanceEditor = true
                                }
                            }
                        )

                        DiscoveredTokensDrawer(tokens: discoveredTokens)

                        AdaptiveCard(padding: 12, cornerRadius: 10) {
                            DetailRowView(title: i18n.txNetwork, value: txChainName, isMonospaced: true)
                        }

                        txDetailSection
                    }
                    .padding(16)
                }

                if let err = errorMessage {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "xmark.octagon.fill")
                            .foregroundStyle(Color.red)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(Color.red)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 3. 底部双按钮操作栏
            HStack(spacing: 12) {
                Button(action: handleReject) {
                    Text(i18n.txRejectConfirm)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 9))
                .disabled(isSending)

                Button(action: signAndBroadcast) {
                    Group {
                        if isSending {
                            HStack(spacing: 6) {
                                ThemedProgressView(size: 13, color: theme.primaryBtnText)
                                Text(i18n.txSummitting)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                            }
                        } else if isEstimatingGas {
                            HStack(spacing: 6) {
                                ThemedProgressView(size: 13, color: theme.primaryBtnText)
                                Text(i18n.txEstimating)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                            }
                        } else {
                            Label(i18n.txSummitConfirm, systemImage: "paperplane.fill")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                }
                .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
                .disabled(isConfirmDisabled)
                .opacity(isConfirmDisabled ? 0.45 : 1.0)
            }
            .padding(16)
        }
    }

    private func collectUnverifiedTokens(intent: TxIntent, chainId: Int, changes: [FormattedAssetChange]) -> [ERC20Token] {
        var unverifiedTokens = extractUnverifiedTokensFromChanges(chainId: chainId, from: changes)
        if let token = extractUnverifiedTokenFromContract(chainId: chainId, from: intent),
           !unverifiedTokens.contains(where: {
               $0.contractAddress.lowercased() == token.contractAddress.lowercased()
           }) {
            unverifiedTokens.append(token)
        }
        return unverifiedTokens
    }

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

    private func updateERC20Allowance(newAmountStr: String, decimals: Int) {
        let clean = newAmountStr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decVal = Decimal(string: clean), decVal >= 0 else { return }

        var scaled = decVal * pow(10, decimals)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)

        let hexAmount = decimalTo64Hex(rounded)

        guard let jsonData = currentRawParams.data(using: .utf8),
              var txArray = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]],
              var txDict = txArray.first,
              let oldData = (txDict["data"] as? String)?.lowercased(),
              oldData.hasPrefix("0x095ea7b3"), oldData.count == 138 else { return }

        let prefix74 = String(oldData.prefix(74))
        txDict["data"] = prefix74 + hexAmount
        txArray[0] = txDict

        if let updatedData = try? JSONSerialization.data(withJSONObject: txArray),
           let updatedJSON = String(data: updatedData, encoding: .utf8) {
            self.editableRawParams = updatedJSON
        }
    }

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
        HStack {
            Text("JSON Payload")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(theme.textSecondary)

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
                .foregroundStyle(isRawJSONCopied ? Color.green : theme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
            }
            .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 5))
        }

        Rectangle()
            .fill(theme.divider)
            .frame(height: 1)

        Text(currentRawParams)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(theme.textSecondary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var chainMismatchBanner: some View {
        let targetChain = datastore.chains.first { $0.chainId == parsedTx.chainId }
        let isKnownChain = (targetChain != nil)
        let warnColor: Color = isKnownChain ? .orange : .red

        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Label(i18n.txChainMismatchWarn, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(warnColor)

                if let target = targetChain {
                    Text(i18n.txChainMismatchFormat(target.name, datastore.currentChain.name))
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(2)
                } else {
                    Text(i18n.txUnkownChainFormat(Int(parsedTx.chainId)))
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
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
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.orange)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(warnColor.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(warnColor.opacity(0.35), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var txDetailSection: some View {
        AdaptiveCard(padding: 12, cornerRadius: 10) {
            VStack(spacing: 10) {
                DetailRowView(title: i18n.txFrom, value: server.shortAddress, isMonospaced: true)

                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)

                HStack {
                    Text(i18n.txEstimateGas)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        if simulationResult.state == .reverted {
                            Text(i18n.txSimulateRevert)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Color.red)
                        } else if simulationResult.state == .failure || (errorMessage != nil && parsedTx.gasLimit == 0) {
                            Text(i18n.txSimulateFailure)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Color.red)
                        } else {
                            Text(parsedTx.estimatedMaxFeeETH)
                                .font(.system(.caption, design: .monospaced))
                                .fontWeight(.medium)
                                .foregroundStyle(theme.textPrimary)
                        }

                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) { showGasEditor = true }
                        }) {
                            HStack(spacing: 3) {
                                Text(String(format: i18n.txTipFormat, selectedGasOption.name, parsedTx.formattedPriorityFee))
                                Image(systemName: "pencil")
                            }
                            .font(.system(size: 10, design: .default))
                            .foregroundStyle(Color.orange)
                            .monospacedDigit()
                        }
                        .buttonStyle(.plain)
                    }
                }

                if parsedTx.isContractCall {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(i18n.txCalldataShort)
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                        Text(parsedTx.dataPreview)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct DetailRowView: View {
    @ObservedObject private var theme = ThemeManager.shared
    let title: String
    let value: String
    var fullCopyValue: String? = nil
    var isMonospaced: Bool = false

    @State private var isCopied = false

    var body: some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            Spacer()

            Text(value)
                .font(isMonospaced ? .system(.caption, design: .monospaced) : .caption)
                .fontWeight(.medium)
                .foregroundStyle(theme.textPrimary)

            if let copyVal = fullCopyValue {
                Button(action: { copyToClipboard(copyVal) }) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(isCopied ? Color.green : theme.textSecondary)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 2))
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
    @ObservedObject private var theme = ThemeManager.shared
    let tokens: [ERC20Token]
    @State private var isExpanded: Bool = false

    var body: some View {
        if !tokens.isEmpty {
            AdaptiveCard(padding: 0, cornerRadius: 12) {
                VStack(spacing: 0) {
                    headerButton

                    if isExpanded {
                        Rectangle()
                            .fill(theme.divider)
                            .frame(height: 1)

                        VStack(spacing: 8) {
                            ForEach(tokens) { token in
                                DiscoveredTokenRow(token: token)
                            }
                        }
                        .padding(12)
                    }
                }
            }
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
                    .foregroundStyle(theme.brandAccent)
                Text(I18n.shared.txFoundTokenFormat(tokens.count))
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text(isExpanded ? I18n.shared.txDrawerCollapse : I18n.shared.txDrawerExpand)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DiscoveredTokenRow: View {
    @ObservedObject private var theme = ThemeManager.shared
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
                        .foregroundStyle(theme.textPrimary)
                    Text(isNFT ? "NFT" : "ERC-20")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isNFT ? Color.purple : theme.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background((isNFT ? Color.purple : theme.textSecondary).opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }

                Text(I18n.shared.txTokenInfoFormat(token.name, token.decimals))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)

                Text(token.contractAddress)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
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
                .foregroundStyle(alreadyAdded ? theme.textSecondary : theme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
            }
            .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 6))
            .disabled(alreadyAdded)
            .opacity(alreadyAdded ? 0.6 : 1.0)
        }
        .padding(10)
        .background(theme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: 1)
        )
    }
}

struct AllowanceEditorOverlayView: View {
    @ObservedObject private var theme = ThemeManager.shared
    let tokenSymbol: String
    let decimals: Int
    let onSave: (String) -> Void
    let onDismiss: () -> Void

    @State private var amountInput: String = ""

    private var isInvalidInput: Bool {
        Decimal(string: amountInput.trimmingCharacters(in: .whitespaces)) == nil
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(I18n.shared.txEditAllowanceFormat(tokenSymbol))
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(IconHoverButtonStyle(padding: 2))
                }

                Text(I18n.shared.txEditAllowanceHint)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)

                HStack(spacing: 8) {
                    ThemedTextField(
                        placeholder: I18n.shared.txEditAllowanceInputHint,
                        text: $amountInput,
                        font: .system(.subheadline, design: .rounded)
                    )

                    Text(tokenSymbol)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textSecondary)
                }

                HStack(spacing: 10) {
                    Button(action: onDismiss) {
                        Text(I18n.shared.appCancel)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))

                    Button(action: {
                        onSave(amountInput)
                        onDismiss()
                    }) {
                        Text(I18n.shared.appConfirm)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                    .disabled(isInvalidInput)
                    .opacity(isInvalidInput ? 0.45 : 1.0)
                }
                .padding(.top, 4)
            }
            .padding(16)
            .frame(width: 276)
            .popoverCardStyle(cornerRadius: 12)
        }
    }
}

struct ParsedEthTransaction {
    let chainId: UInt64
    let fromAddress: String
    let toAddress: String
    let rawValueHex: String
    let rawDataHex: String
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

    var estimatedMaxFeeETH: String {
        guard gasLimit > 0, maxFeeGwei > 0 else { return I18n.shared.txEstimating }
        let eth = (Double(gasLimit) * maxFeeGwei) / 1e9
        return String(format: "~%.6f ETH", eth)
    }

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
                priorityFeeGwei: 0
            )
        }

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

        let valHex = (tx["value"] as? String) ?? "0x0"
        let valWei = hexToUInt64(valHex)
        let valETH = String(format: "%.6f", Double(valWei) / 1e18)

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
