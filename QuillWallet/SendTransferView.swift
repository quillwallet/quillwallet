import SwiftUI

struct SendTransferView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var server: WalletWSServer
    @ObservedObject var addressBook = DatastoreManager.shared
    @Binding var isPresented: Bool
    
    // 新增：支持从代币详情页预选代入
    var initialToken: ERC20Token? = nil

    @ObservedObject var datastore = DatastoreManager.shared
    @State private var selectedToken: ERC20Token? = nil
    @State private var isAssetPickerExpanded: Bool = false

    @State private var draftRequest: PendingSignRequest? = nil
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
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            draftRequest = nil
                        }
                    },
                    onComplete: { _ in
                        draftRequest = nil
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            isPresented = false
                        }
                    }
                )
                .transition(.move(edge: .trailing))
                .zIndex(3)
            } else {
                transferContentView.zIndex(1).onAppear {
                    if selectedToken == nil, let preset = initialToken {
                        selectedToken = preset
                    }
                }
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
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
                            .font(.system(size: 12, weight: .semibold))
                        Text(i18n.appNavBack)
                            .font(.subheadline)
                    }
                    .foregroundStyle(theme.textPrimary)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 2))

                Spacer()
                Text(i18n.sendTitle)
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text(i18n.appNavBack)
                }
                .padding(2)
                .hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.bgSurface.opacity(0.6))

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 发送方卡片
                    AdaptiveCard(padding: 12, cornerRadius: 10) {
                        HStack {
                            Text(i18n.sendFrom)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(server.shortAddress)
                                .font(.system(.caption, design: .monospaced))
                                .fontWeight(.medium)
                                .foregroundStyle(theme.textPrimary)
                        }
                    }

                    recipientSearchSection
                    assetSelectionCard
                    amountInputSection
                }
                .padding(16)
            }

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            // 底部下一步主按钮
            Button(action: buildDraftTransactionAndNext) {
                HStack(spacing: 6) {
                    Text(i18n.sendNext)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }
            .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
            .disabled(!isValidInput)
            .opacity(isValidInput ? 1.0 : 0.45)
            .padding(16)
        }
    }

    private var recipientSearchSection: some View {
        AdaptiveCard(padding: 12, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(i18n.sendToAddressHint)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textSecondary)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)

                    TextField(i18n.sendInputAddressHint, text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .onChange(of: searchQuery) { handleSearchQueryChange() }

                    if !searchQuery.isEmpty {
                        Button(action: clearRecipient) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(theme.textSecondary)
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(theme.bgCanvas)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            selectedContact != nil ? Color.green.opacity(0.6) : theme.borderSubtle,
                            lineWidth: 1
                        )
                )

                if let locked = selectedContact {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.green)
                            .font(.caption)
                        Text(i18n.sendLockedFormat(locked.name))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.green)
                        Spacer()
                        Text("\(locked.address.prefix(8))...\(locked.address.suffix(6))")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.green.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if !matchedContacts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(matchedContacts) { item in
                            Button(action: { lockRecipient(item) }) {
                                HStack {
                                    Text(item.name)
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Text("\(item.address.prefix(6))...\(item.address.suffix(4))")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(theme.textSecondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if item.id != matchedContacts.last?.id {
                                Rectangle()
                                    .fill(theme.divider)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .background(theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme.borderSubtle, lineWidth: 1)
                    )
                } else if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle")
                        Text(i18n.sendNotFound)
                    }
                    .font(.caption2)
                    .foregroundStyle(Color.orange)
                    .padding(.top, 2)
                }
            }
        }
    }

    private var assetSelectionCard: some View {
        AdaptiveCard(padding: 12, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(i18n.sendSendConfirm)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textSecondary)

                VStack(spacing: 0) {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isAssetPickerExpanded.toggle()
                        }
                    }) {
                        assetMenuLabel
                    }
                    .buttonStyle(.plain)

                    if isAssetPickerExpanded {
                        Rectangle()
                            .fill(theme.divider)
                            .frame(height: 1)
                            .padding(.horizontal, 8)

                        VStack(spacing: 3) {
                            ForEach(datastore.visibleTokens(server.currentChain.chainId)) { token in
                                assetOptionRow(token)
                            }
                        }
                        .padding(6)
                    }
                }
                .background(theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isAssetPickerExpanded ? theme.brandAccent.opacity(0.5) : theme.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
        }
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
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.brandAccent)
                    .frame(width: 24, height: 24)
                    .background(theme.brandAccent.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(token.symbol)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)
                    Text(token.name)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(theme.brandAccent)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? theme.brandAccent.opacity(0.12) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var assetMenuLabel: some View {
        HStack(spacing: 10) {
            if let token = selectedToken {
                Image(systemName: token.displayIcon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.brandAccent)
                    .frame(width: 26, height: 26)
                    .background(theme.brandAccent.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(token.symbol)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)
                    Text(token.name)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
            } else {
                Text(i18n.sendAssetSelectHint)
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2)
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private var amountInputSection: some View {
        AdaptiveCard(padding: 12, cornerRadius: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(i18n.sendAssetAmountHint)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textSecondary)

                ThemedTextField(
                    placeholder: i18n.sendInputAmountHint,
                    text: $ethAmount,
                    font: .system(.body, design: .monospaced),
                    useCanvasBackground: true
                )

                if let err = errorMessage {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                }
            }
        }
    }
}

extension SendTransferView {
    private func handleSearchQueryChange() {
        let clean = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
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
        guard selectedContact != nil,
              selectedToken != nil,
              let val = Double(ethAmount), val > 0 else { return false }
        return true
    }

    private func ethToHexWei(_ ethStr: String) -> String {
        guard let ethVal = Double(ethStr), ethVal > 0 else { return "0x0" }
        return "0x" + String(UInt64(ethVal * 1e18), radix: 16)
    }

    private func amountToHexUnits(_ amountStr: String, decimals: Int) -> String? {
        let clean = amountStr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decVal = Decimal(string: clean), decVal > 0 else { return nil }

        var scaled = decVal * pow(10, decimals)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)

        let uintVal = NSDecimalNumber(decimal: rounded).uint64Value
        guard uintVal > 0 else { return nil }
        return String(uintVal, radix: 16)
    }

    private func encodeERC20TransferData(toAddress: String, amountHexNoPrefix: String) -> String {
        let methodID = "0xa9059cbb"
        let cleanTo = toAddress.lowercased().replacingOccurrences(of: "0x", with: "")
        let paddedTo = String(repeating: "0", count: max(0, 64 - cleanTo.count)) + cleanTo
        let paddedAmount = String(repeating: "0", count: max(0, 64 - amountHexNoPrefix.count)) + amountHexNoPrefix
        return methodID + paddedTo + paddedAmount
    }

    private func buildDraftTransactionAndNext() {
        guard let recipient = selectedContact,
              let token = selectedToken,
              let hexNoPrefix = amountToHexUnits(ethAmount, decimals: token.decimals) else { return }

        var txDict: [String: Any] = [
            "chainId": "0x" + String(token.chainId, radix: 16),
            "from": server.walletAddress,
        ]

        if token.resolvedType == .native {
            txDict["to"] = recipient.address
            txDict["value"] = "0x" + hexNoPrefix
            txDict["data"] = "0x"
        } else {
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
