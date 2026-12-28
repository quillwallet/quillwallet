import SwiftUI

struct SendTransferView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var addressBook = DatastoreManager.shared
    @Binding var isPresented: Bool
    
    // token selection
    @ObservedObject var datastore = DatastoreManager.shared
    @State private var selectedToken: ERC20Token? = nil
    @State private var isAssetPickerExpanded: Bool = false

    @State private var draftRequest: PendingSignRequest? = nil // 存放构造好的待确认请求
    @State private var searchQuery: String = ""
    @State private var selectedContact: ContactItem? = nil
    @State private var ethAmount: String = ""
    @State private var errorMessage: String?
    
    private var matchedContacts: [ContactItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }
        return addressBook.contacts.filter {
            $0.name.lowercased().contains(query) || $0.address.lowercased().contains(query)
        }
    }
    
    var body: some View {
        ZStack {
            if let req = draftRequest {
                TransactionConfirmView(
                    server: server,
                    request: req,
                    onCancel: {
                        // 点击“取消/上一步”：仅关闭确认页，退回当前表单页修改金额或联系人
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            draftRequest = nil
                        }
                    },
                    onComplete: { txHash in
                        // 交易广播完成：同时关闭确认页和转账表单页，直接丝滑返回资产主页
                        draftRequest = nil
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            isPresented = false
                        }
                    }
                )
                .transition(.move(edge: .trailing))
                .zIndex(3)
            } else {
                transferContentView.zIndex(1)
            }
        }
    }
    
    private var transferContentView: some View {
        VStack(spacing: 0) {
            // 顶部导航栏
            HStack {
                Button(action: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        isPresented = false
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)
                
                Spacer()
                Text(i18n.sendTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).opacity(0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))
            
            Divider()
            
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 发送方卡片
                    HStack {
                        Text(i18n.sendFrom).font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text(server.shortAddress).font(.system(.caption, design: .monospaced)).fontWeight(.medium)
                    }
                    .padding(10)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    
                    // TODO 网络选择区域
                    
                    // 搜索地址簿输入区
                    recipientSearchSection
                   
                    
                    // 资产选择区域
                    assetSelectionCard
                    
                    // 金额与 Gas 预估区（第 3 段）
                    amountInputSection
                }
                .padding(16)
            }.scrollIndicators(.hidden)
            
            Divider()
            
            // 底部发送按钮
            Button(action: buildDraftTransactionAndNext) {
                HStack {
                    Text(i18n.sendNext)
                    Image(systemName: "arrow.right")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!isValidInput)
            .padding(16)
        }
    }
    
    private var recipientSearchSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(i18n.sendToAddressHint).font(.caption).fontWeight(.medium)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.caption).foregroundColor(.secondary)
                TextField(i18n.sendInputAddressHint, text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(.caption, design: .monospaced))
                    .onChange(of: searchQuery) { handleSearchQueryChange() }

                if !searchQuery.isEmpty {
                    Button(action: clearRecipient) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary).font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(8)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selectedContact != nil ? Color.green.opacity(0.6) : Color.primary.opacity(0.15), lineWidth: 1))

            if let locked = selectedContact {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundColor(.green).font(.caption)
                    Text(i18n.sendLockedFormat(locked.name))
                        .font(.caption2).fontWeight(.semibold).foregroundColor(.green)
                    Spacer()
                    Text("\(locked.address.prefix(8))...\(locked.address.suffix(6))").font(.system(.caption2, design: .monospaced)).foregroundColor(.secondary)
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(Color.green.opacity(0.1)).cornerRadius(6)
            } else if !matchedContacts.isEmpty {
                VStack(spacing: 0) {
                    ForEach(matchedContacts) { item in
                        Button(action: { lockRecipient(item) }) {
                            HStack {
                                Text(item.name).font(.caption).fontWeight(.semibold)
                                Spacer()
                                Text("\(item.address.prefix(6))...\(item.address.suffix(4))").font(.system(.caption2, design: .monospaced)).foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if item.id != matchedContacts.last?.id { Divider() }
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor)).cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12), lineWidth: 1))
            } else if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.circle")
                    Text(i18n.sendNotFound)
                }
                .font(.caption2).foregroundColor(.orange).padding(.top, 2)
            }
        }
    }
    
    private var assetSelectionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(i18n.sendSendConfirm)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(.secondary)

            VStack(spacing: 0) {
                // 1. 顶部当前选中资产栏（点击展开/收起）
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isAssetPickerExpanded.toggle()
                    }
                }) {
                    assetMenuLabel
                }
                .buttonStyle(.plain)

                // 2. 展开后的自定义代币选择列表
                if isAssetPickerExpanded {
                    Divider()
                        .padding(.horizontal, 8)

                    VStack(spacing: 2) {
                        ForEach(datastore.visibleTokens(server.currentChain.chainId)) { token in
                            assetOptionRow(token)
                        }
                    }
                    .padding(6)
                }
            }
            .background(Color.secondary.opacity(0.06))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isAssetPickerExpanded ? Color.accentColor.opacity(0.4) : Color.clear, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder
    private func assetOptionRow(_ token: ERC20Token) -> some View {
        let isSelected = selectedToken?.id == token.id
        Button(action: {
            selectedToken = token
            withAnimation(.easeInOut(duration: 0.18)) {
                isAssetPickerExpanded = false
            }
        }) {
            HStack(spacing: 10) {
                Image(systemName: token.displayIcon)
                    .font(.subheadline)
                    .foregroundColor(.accentColor)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(token.symbol)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                    Text(token.name)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            .cornerRadius(6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    @ViewBuilder
    private var assetMenuLabel: some View {
        HStack(spacing: 10) {
            if let token = selectedToken {
                Image(systemName: token.displayIcon)
                    .font(.body)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 1) {
                    Text(token.symbol)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                    Text(token.name)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            } else {
                Text(i18n.sendAssetSelectHint)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.06))
        .cornerRadius(8)
        .contentShape(Rectangle())
    }


    private var amountInputSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(i18n.sendAssetAmountHint).font(.caption).fontWeight(.medium)
                TextField(i18n.sendInputAmountHint, text: $ethAmount)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onChange(of: ethAmount) { }
            }
            
            if let err = errorMessage {
                Text(err).font(.caption).foregroundColor(.red)
            }
        }
    }
}

extension SendTransferView {
    private func handleSearchQueryChange() {
        let clean = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        // 1. 如果已经锁定了某人，且当前文本框显示的正是该联系人的完整地址，则保持锁定
        if let locked = selectedContact, clean.lowercased() == locked.address.lowercased() {
            return
        }
        selectedContact = nil

        if clean.hasPrefix("0x"), clean.count == 42,
           let exactMatch = addressBook.contacts.first(where: { $0.address.lowercased() == clean.lowercased() }) {
            lockRecipient(exactMatch)
        }
    }

    private func lockRecipient(_ contact: ContactItem) {
        selectedContact = contact
        searchQuery = contact.address
    }

    private func clearRecipient() {
        searchQuery = ""
        selectedContact = nil
    }

    private var isValidInput: Bool {
        guard selectedContact != nil, let val = Double(ethAmount), val > 0 else { return false }
        return true
    }

    private func ethToHexWei(_ ethStr: String) -> String {
        guard let ethVal = Double(ethStr), ethVal > 0 else { return "0x0" }
        return "0x" + String(UInt64(ethVal * 1e18), radix: 16)
    }

    /// 高精度十进制金额转十六进制最小单位字符串（支持 6 位、18 位等任意 decimals）
    private func amountToHexUnits(_ amountStr: String, decimals: Int) -> String? {
        let clean = amountStr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decVal = Decimal(string: clean), decVal > 0 else { return nil }

        // 计算 decVal * 10^decimals 并取整
        var scaled = decVal * pow(10, decimals)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)

        // 转换为 UInt64（日常转账金额均在 UInt64 范围内；若需支持超大额可改用 BigInt/NSDecimalNumber 循环除 16）
        let uintVal = NSDecimalNumber(decimal: rounded).uint64Value
        guard uintVal > 0 else { return nil }
        return String(uintVal, radix: 16)
    }

    /// 构造标准 ERC-20 transfer(address to, uint256 value) 的 68 字节 calldata
    private func encodeERC20TransferData(toAddress: String, amountHexNoPrefix: String) -> String {
        let methodID = "0xa9059cbb" // keccak256("transfer(address,uint256)") 前 4 字节
        let cleanTo = toAddress.lowercased().replacingOccurrences(of: "0x", with: "")
        let paddedTo = String(repeating: "0", count: max(0, 64 - cleanTo.count)) + cleanTo
        let paddedAmount = String(repeating: "0", count: max(0, 64 - amountHexNoPrefix.count)) + amountHexNoPrefix
        return methodID + paddedTo + paddedAmount
    }

    /// 构造交易协议（自动区分原生 ETH 转账与 ERC-20 合约调用）并拉起确认页
    private func buildDraftTransactionAndNext() {
        guard let recipient = selectedContact,
              let token = selectedToken,
              let hexNoPrefix = amountToHexUnits(ethAmount, decimals: token.decimals) else { return }

        var txDict: [String: Any] = [
            "chainId": "0x" + String(token.chainId, radix: 16),
            "from": server.walletAddress,
        ]

        if token.resolvedType == .native {
            // 原生 ETH 转账：直接发给收款人，value 为金额，data 为空
            txDict["to"] = recipient.address
            txDict["value"] = "0x" + hexNoPrefix
            txDict["data"] = "0x"
        } else {
            // ERC-20 代币转账：发给代币合约地址，value 为 0，data 为 ABI 编码的 transfer 调用
            txDict["to"] = token.contractAddress
            txDict["value"] = "0x0"
            txDict["data"] = encodeERC20TransferData(toAddress: recipient.address, amountHexNoPrefix: hexNoPrefix)
        }

        guard let data = try? JSONSerialization.data(withJSONObject: [txDict]),
              let jsonStr = String(data: data, encoding: .utf8) else { return }

        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            self.draftRequest = PendingSignRequest(
                id: 0,
                origin: i18n.appName,
                method: "eth_sendTransaction",
                rawParams: jsonStr,
                connection: nil
            )
        }
    }
}

