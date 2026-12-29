import SwiftUI

struct AddCustomTokenView: View {
    @Binding var isPresented: Bool

    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var datastore = DatastoreManager.shared
    @State private var selectedChain: ChainConfig = DatastoreManager.shared.currentChain
    @State private var addressInput: String = ""
    @State private var isFetching: Bool = false
    @State private var fetchedToken: FetchedTokenMetadata? = nil
    @State private var errorMsg: String? = nil

    private var isSubmitDisabled: Bool {
        fetchedToken == nil || isFetching
    }

    var body: some View {
        VStack(spacing: 0) {
            // 1. 统一二级页面顶部导航栏（紧凑高度）
            HStack {
                Button(action: closePage) {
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
                Text(i18n.addTokenTitle)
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

            // 2. 主体内容区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 网络选择与合约地址输入卡片
                    AdaptiveCard(padding: 14, cornerRadius: 12) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(i18n.addTokenChainSelectHint)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(theme.textSecondary)

                                Spacer()

                                ThemedMenuPicker(
                                    title: selectedChain.name,
                                    selection: $selectedChain
                                ) {
                                    ForEach(datastore.chains) { chain in
                                        Button(action: {
                                            selectedChain = chain
                                            handleAddressChanged(addressInput)
                                        }) {
                                            HStack {
                                                Text(chain.name)
                                                if chain.chainId == selectedChain.chainId {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                }

                            }

                            Rectangle()
                                .fill(theme.divider)
                                .frame(height: 1)

                            Text(i18n.addTokenTokenHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.textSecondary)

                            ThemedTextField(
                                placeholder: i18n.addTokenInputHint,
                                text: $addressInput,
                                font: .system(.caption, design: .monospaced),
                                useCanvasBackground: true
                            )
                            .onChange(of: addressInput) { _, newValue in
                                handleAddressChanged(newValue)
                            }
                        }
                    }

                    // 实时识别状态与代币信息预览卡片
                    if isFetching {
                        HStack(spacing: 8) {
                            ThemedProgressView(size: 14)
                            Text(i18n.addTokenDetectingFormat(selectedChain.name))
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    } else if let token = fetchedToken {
                        AdaptiveCard(padding: 14, cornerRadius: 12) {
                            VStack(spacing: 9) {
                                HStack {
                                    Label(
                                        token.decimals == 0 ? i18n.addTokenFoundERC721 : i18n.addTokenFoundERC20,
                                        systemImage: "checkmark.seal.fill"
                                    )
                                    .font(.caption2)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Color.green)
                                    Spacer()
                                }

                                Rectangle()
                                    .fill(theme.divider)
                                    .frame(height: 1)

                                HStack {
                                    Text(i18n.addTokenTokenSymbol)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Spacer()
                                    Text(token.symbol)
                                        .font(.subheadline)
                                        .fontWeight(.bold)
                                        .foregroundStyle(theme.textPrimary)
                                }

                                HStack {
                                    Text(i18n.addTokenTokenName)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Spacer()
                                    Text(token.name)
                                        .font(.caption)
                                        .foregroundStyle(theme.textPrimary)
                                }

                                HStack {
                                    Text(i18n.addTokenTokenDecimals)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Spacer()
                                    Text("\(token.decimals)")
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(theme.textPrimary)
                                }
                            }
                        }
                    } else if let err = errorMsg {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err)
                        }
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 4)
                    }

                    // 底部确认添加主按钮
                    Button(action: confirmAddToken) {
                        Text(i18n.addTokenAddConfirm)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 9))
                    .disabled(isSubmitDisabled)
                    .opacity(isSubmitDisabled ? 0.45 : 1.0)
                }
                .padding(16)
            }
        }
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func handleAddressChanged(_ raw: String) {
        let cleanAddr = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetChain = selectedChain
        fetchedToken = nil
        errorMsg = nil

        guard !cleanAddr.isEmpty else { return }
        guard cleanAddr.hasPrefix("0x"), cleanAddr.count == 42 else {
            if cleanAddr.count >= 42 {
                errorMsg = i18n.addTokenAddressWarn
            }
            return
        }

        if datastore.getToken(targetChain.chainId, byAddress: cleanAddr) != nil {
            errorMsg = String(format: i18n.addTokenExistFormat, targetChain.name)
            return
        }

        isFetching = true
        Task {
            let meta = await datastore.fetchTokenMetadata(contractAddress: cleanAddr, rpcURL: targetChain.rpcURL)
            await MainActor.run {
                let latestInput = addressInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard latestInput == cleanAddr, selectedChain.chainId == targetChain.chainId else { return }

                isFetching = false
                if let meta = meta {
                    fetchedToken = meta
                } else {
                    errorMsg = i18n.addTokenNotFoundFormat(targetChain.name)
                }
            }
        }
    }

    private func confirmAddToken() {
        guard let meta = fetchedToken else { return }

        let newToken = ERC20Token(
            chainId: selectedChain.chainId,
            contractAddress: meta.address,
            symbol: meta.symbol,
            name: meta.name,
            decimals: meta.decimals,
            type: meta.decimals == 0 ? .erc721 : .erc20
        )
        try? datastore.addToken(newToken)
        closePage()
    }
}
