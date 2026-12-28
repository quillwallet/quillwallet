import SwiftUI

struct AddCustomTokenView: View {
    @Binding var isPresented: Bool

    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var datastore = DatastoreManager.shared
    @State private var selectedChain: ChainConfig = DatastoreManager.shared.currentChain
    @State private var addressInput: String = ""
    @State private var isFetching: Bool = false
    @State private var fetchedToken: FetchedTokenMetadata? = nil
    @State private var errorMsg: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            // 1. 统一二级页面顶部导航栏
            HStack {
                Button(action: closePage) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)

                Spacer()
                Text(i18n.addTokenTitle).font(.headline)
                Spacer()
                Text(i18n.appNavBack).hidden()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 主体内容区
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 网络选择与合约地址输入卡片
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(i18n.addTokenChainSelectHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.secondary)

                            Spacer()

                            Picker("", selection: $selectedChain) {
                                ForEach(datastore.chains) { chain in
                                    Text(chain.name).tag(chain)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .onChange(of: selectedChain) { _, _ in
                                // 切换网络时重新按新网络校验并查询当前已输入的合约地址
                                handleAddressChanged(addressInput)
                            }
                        }

                        Divider()

                        Text(i18n.addTokenTokenHint)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        TextField(i18n.addTokenInputHint, text: $addressInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.caption, design: .monospaced))
                            .onChange(of: addressInput) { _, newValue in
                                handleAddressChanged(newValue)
                            }
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    // 实时识别状态与代币信息预览卡片
                    if isFetching {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(i18n.addTokenDetectingFormat(selectedChain.name))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    } else if let token = fetchedToken {
                        VStack(spacing: 8) {
                            HStack {
                                Label(token.decimals == 0 ? i18n.addTokenFoundERC721 : i18n.addTokenFoundERC20, systemImage: "checkmark.seal.fill")
                                    .font(.caption2)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.primary)
                                Spacer()
                            }

                            Divider()

                            HStack {
                                Text(i18n.addTokenTokenSymbol)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(token.symbol)
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                            }

                            HStack {
                                Text(i18n.addTokenTokenName)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(token.name)
                                    .font(.caption)
                            }

                            HStack {
                                Text(i18n.addTokenTokenDecimals)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(token.decimals)")
                                    .font(.system(.caption, design: .monospaced))
                            }
                        }
                        .padding(14)
                        .background(Color.secondary.opacity(0.05))
                        .cornerRadius(12)
                    } else if let err = errorMsg {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err)
                        }
                        .font(.caption2)
                        .foregroundColor(.red)
                        .padding(.horizontal, 4)
                    }

                    // 底部确认添加主按钮
                    Button(action: confirmAddToken) {
                        Text(i18n.addTokenAddConfirm)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(fetchedToken == nil || isFetching)
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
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
                // 防止输入变化或切换网络后旧请求回写覆盖新状态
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

