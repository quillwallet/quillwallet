import SwiftUI

// ============================================================================
// 1. 入口路由分发器：普通请求走轻量气泡，发送交易走高安全独立确认页
// ============================================================================
struct SignerPopoverView: View {
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    let request: PendingSignRequest

    private func dismiss() {
        NotificationCenter.default.post(name: Notification.Name("CloseWalletPanel"), object: nil)
    }

    var body: some View {
        Group {
            if request.method == "eth_sendTransaction" {
                TransactionConfirmView(
                    server: server,
                    request: request,
                    onCancel: {
                        server.sendResponse(
                            id: request.id,
                            result: nil,
                            error: ["code": 4001, "message": "User rejected the request."],
                            to: request.connection
                        )
                        if server.requestQueue.isEmpty {
                            dismiss()
                        }
                    },
                    onComplete: { txHash in
                        server.sendResponse(
                            id: request.id,
                            result: txHash,
                            error: nil,
                            to: request.connection
                        )
                        if server.requestQueue.isEmpty {
                            dismiss()
                        }
                    }
                )
            } else {
                StandardRequestBubbleView(server: server, request: request)
            }
        }
    }
}

// ============================================================================
// 2. 轻量对话气泡页面（用于连接钱包、普通文本登录签名等低风险操作）
// ============================================================================
struct StandardRequestBubbleView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var keystore = KeystoreManager.shared
    let request: PendingSignRequest
    
    @State private var showRawData: Bool = false
    @State private var isRawCopied: Bool = false
    
    private func dismiss() {
        NotificationCenter.default.post(name: Notification.Name("CloseWalletPanel"), object: nil)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // 1. 顶部 DApp 来源标题栏
            HStack(spacing: 10) {
                Circle()
                    .fill(theme.brandAccent.opacity(0.14))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: headerIcon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.brandAccent)
                    )
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(cleanDomain(request.origin))
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)
                    Text(subtitleText)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Text(server.currentChain.name)
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(theme.borderSubtle, lineWidth: 1)
                    )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))
            
            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)
            
            // 2. 中间定制化意图展示区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    switch request.method {
                    case "eth_requestAccounts", "eth_accounts", "wallet_requestPermissions":
                        connectPermissionCard
                    case "personal_sign":
                        personalSignCard
                    case "eth_signTypedData_v4":
                        typedDataCard
                    default:
                        fallbackRequestCard
                    }
                    
                    rawPayloadDisclosureCard
                }
                .padding(16)
            }
            
            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)
            
            // 3. 底部快捷操作栏（拒绝 / 允许授权）
            HStack(spacing: 12) {
                Button(action: {
                    server.sendResponse(
                        id: request.id,
                        result: nil,
                        error: ["code": 4001, "message": "User rejected request"],
                        to: request.connection
                    )
                    if server.requestQueue.isEmpty {
                        dismiss()
                    }
                }) {
                    Text(i18n.signRejectConfirm)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 9))
                
                Button(action: handleApprove) {
                    Label(approveButtonTitle, systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            }
            .padding(16)
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }
    
    // 定制卡片 A：连接钱包授权卡片
    private var connectPermissionCard: some View {
        AdaptiveCard(padding: 14, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "link.badge.plus")
                        .foregroundStyle(theme.brandAccent)
                    Text(i18n.signRequestAccount)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundStyle(theme.textPrimary)
                }
                
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 28, height: 28)
                        .overlay(
                            Image(systemName: "person.fill.checkmark")
                                .font(.caption)
                                .foregroundStyle(Color.green)
                        )
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(keystore.currentAccount?.name ?? "当前账户")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textPrimary)
                        Text(server.shortAddress)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                    }
                    
                    Spacer()
                    
                    Text(i18n.signAccountUsing)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .padding(10)
                .background(theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: 1)
                )
                
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
                
                VStack(alignment: .leading, spacing: 6) {
                    Label(i18n.signAccountPerm1, systemImage: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                    Label(i18n.signAccountPerm2, systemImage: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
    }
    
    // 定制卡片 B：普通消息签名卡片 (personal_sign)
    private var personalSignCard: some View {
        AdaptiveCard(padding: 14, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(i18n.signRequestPersonal)
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.textPrimary)
                
                Text(decodedPersonalMessage)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.bgCanvas)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme.borderSubtle, lineWidth: 1)
                    )
                
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(theme.textSecondary)
                    Text(i18n.signPersonalInfo)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
    }
    
    // 定制卡片 C：结构化数据签名卡片 (eth_signTypedData_v4)
    private var typedDataCard: some View {
        let parsed = parseTypedDataSummary()
        
        return AdaptiveCard(padding: 14, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(i18n.signRequestTypeV4)
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.textPrimary)
                
                VStack(spacing: 6) {
                    HStack {
                        Text(i18n.signType4Proto)
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text(parsed.domainName)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textPrimary)
                    }
                    
                    if !parsed.primaryType.isEmpty {
                        HStack {
                            Text(i18n.signType4Struct)
                                .font(.caption2)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(parsed.primaryType)
                                .font(.system(.caption2, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.14))
                                .foregroundStyle(Color.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                    
                    if !parsed.verifyingContract.isEmpty {
                        HStack {
                            Text(i18n.signType4Contract)
                                .font(.caption2)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(formatContractDisplay(parsed.verifyingContract))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                        }
                    }
                }
                .padding(10)
                .background(theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: 1)
                )
                
                if !parsed.message.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(i18n.signType4Message)
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textSecondary)
                        
                        Text(parsed.message)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.bgCanvas)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
                            )
                    }
                }
            }
        }
    }
    
    // 定制卡片 D：其他未知 RPC 请求兜底卡片
    private var fallbackRequestCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.orange)
                Text(i18n.signRequestUnkown)
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.textPrimary)
            }
            
            Text(String(format: i18n.signMethodFormat, request.method))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
            
            Text(i18n.signRequestWarn)
                .font(.caption2)
                .foregroundStyle(theme.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.4), lineWidth: 1)
        )
    }
    
    // 统一底部折叠抽屉：查看原始请求报文
    private var rawPayloadDisclosureCard: some View {
        AdaptiveCard(padding: 0, cornerRadius: 10) {
            VStack(spacing: 0) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showRawData.toggle()
                    }
                }) {
                    HStack {
                        Text(i18n.signDiscloureFormat(request.method))
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Image(systemName: showRawData ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                if showRawData {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(height: 1)
                    
                    VStack(alignment: .trailing, spacing: 6) {
                        Button(action: {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(prettyRawJSON, forType: .string)
                            withAnimation { isRawCopied = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                withAnimation { isRawCopied = false }
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: isRawCopied ? "checkmark" : "doc.on.doc")
                                Text(isRawCopied ? i18n.signCopied : i18n.signCopyRequest)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isRawCopied ? Color.green : theme.brandAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 5))
                        
                        Text(prettyRawJSON)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .background(theme.bgCanvas.opacity(0.6))
                }
            }
        }
    }
    
    // 业务逻辑与签名授权执行
    private func handleApprove() {
        server.resetAutoLockTimer()
        
        switch request.method {
        case "eth_requestAccounts", "eth_accounts":
            server.addAuthorizedOrigin(request.origin)
            server.sendResponse(id: request.id, result: [server.walletAddress], error: nil, to: request.connection)
            
        case "wallet_requestPermissions":
            server.addAuthorizedOrigin(request.origin)
            let perms: [[String: Any]] = [
                [
                    "parentCapability": "eth_accounts",
                    "caveats": [
                        ["type": "restrictReturnedAccounts", "value": [server.walletAddress]]
                    ]
                ]
            ]
            server.sendResponse(id: request.id, result: perms, error: nil, to: request.connection)
            
        case "personal_sign":
            guard let privKey = server.unlockedPrivateKey, !privKey.isEmpty else { return }
            if case .success(let signature) = EthSignerBridge.personalSign(privateKey: privKey, rawParamsJSON: request.rawParams) {
                server.sendResponse(id: request.id, result: signature, error: nil, to: request.connection)
            }
            
        case "eth_signTypedData_v4":
            guard let privKey = server.unlockedPrivateKey, !privKey.isEmpty else { return }
            switch EthSignerBridge.signTypedDataV4(privateKey: privKey, rawParamsJSON: request.rawParams) {
            case .success(let signature):
                server.sendResponse(id: request.id, result: signature, error: nil, to: request.connection)
            case .failure(let err):
                server.sendResponse(id: request.id, result: nil, error: ["code": -32603, "message": err.localizedDescription], to: request.connection)
            }
        default:
            server.sendResponse(id: request.id, result: "0x", error: nil, to: request.connection)
        }
        
        if server.requestQueue.isEmpty {
            dismiss()
        }
    }
    
    private var isSignMessage: Bool {
        request.method == "personal_sign" || request.method == "eth_signTypedData_v4"
    }

    private var headerIcon: String {
        isSignMessage ? "signature" : "globe"
    }

    private var subtitleText: String {
        isSignMessage ? i18n.signRequestSign : i18n.signRequestConnect
    }

    private var approveButtonTitle: String {
        isSignMessage ? i18n.signSignConfirm : i18n.signConnectConfirm
    }

    private var decodedPersonalMessage: String {
        if let data = request.rawParams.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
           let hexMsg = arr.first {
            let cleanHex = hexMsg.replacingOccurrences(of: "0x", with: "")
            if let decoded = decodeHexToUTF8(cleanHex), !decoded.isEmpty {
                return decoded
            }
            return hexMsg
        }
        return request.rawParams
    }

    private var prettyRawJSON: String {
        if request.method == "eth_signTypedData_v4",
           let data = request.rawParams.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
           arr.count >= 2,
           let typedStr = arr[1] as? String,
           let typedData = typedStr.data(using: .utf8),
           let jsonObj = try? JSONSerialization.jsonObject(with: typedData),
           let prettyData = try? JSONSerialization.data(withJSONObject: jsonObj, options: [.prettyPrinted, .sortedKeys]),
           let prettyStr = String(data: prettyData, encoding: .utf8) {
            return prettyStr
        }
        if let data = request.rawParams.data(using: .utf8),
           let jsonObj = try? JSONSerialization.jsonObject(with: data),
           let prettyData = try? JSONSerialization.data(withJSONObject: jsonObj, options: [.prettyPrinted, .sortedKeys]),
           let prettyStr = String(data: prettyData, encoding: .utf8) {
            return prettyStr
        }
        return request.rawParams
    }

    private struct TypedDataSummary {
        let domainName: String
        let primaryType: String
        let verifyingContract: String
        let message: String
    }

    private func parseTypedDataSummary() -> TypedDataSummary {
        guard let data = request.rawParams.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
              arr.count >= 2,
              let typedStr = arr[1] as? String,
              let typedData = typedStr.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: typedData) as? [String: Any] else {
            return TypedDataSummary(domainName: i18n.signType4UnkownProto, primaryType: "", verifyingContract: "", message: "")
        }

        let domain = root["domain"] as? [String: Any] ?? [:]
        let domainName = (domain["name"] as? String) ?? i18n.signType4UnkownProto
        let verifyingContract = (domain["verifyingContract"] as? String) ?? ""
        let primaryType = (root["primaryType"] as? String) ?? ""
        var message = ""

        if let messageObj = root["message"],
           let msgData = try? JSONSerialization.data(withJSONObject: messageObj, options: [.prettyPrinted, .sortedKeys]),
           let msgStr = String(data: msgData, encoding: .utf8) {
            message = msgStr
        }

        return TypedDataSummary(
            domainName: domainName,
            primaryType: primaryType,
            verifyingContract: verifyingContract,
            message: message
        )
    }

    private func formatContractDisplay(_ address: String) -> String {
        if let contact = DatastoreManager.shared.contacts.first(where: {
            $0.address.caseInsensitiveCompare(address) == .orderedSame
        }) {
            return "\(contact.name) (\(address.prefix(6))...\(address.suffix(4)))"
        }
        if address.count > 14 {
            return "\(address.prefix(8))...\(address.suffix(6))"
        }
        return address
    }

    private func decodeHexToUTF8(_ hex: String) -> String? {
        guard hex.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let nextIndex = hex.index(index, offsetBy: 2)
            if let byte = UInt8(hex[index..<nextIndex], radix: 16) {
                bytes.append(byte)
            } else {
                return nil
            }
            index = nextIndex
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private func cleanDomain(_ origin: String) -> String {
        origin.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }
}

