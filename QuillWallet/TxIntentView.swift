import SwiftUI

struct TxIntentView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    let intent: TxIntent?
    var simulationResult: TxSimulationResult = TxSimulationResult()
    var onEditAllowance: (() -> Void)? = nil

    var body: some View {
        switch intent {
        case nil:
            loadingCard
        case .nativeTransfer(let toAddr, let contactName, let ethAmount):
            nativeTransferCard(toAddr: toAddr, contactName: contactName, ethAmount: ethAmount)

        case .erc20Transfer(let contractAddr, let symbol, let name, let type, _, let toAddr, let contactName, let amount, let isKnown):
            erc20TransferCard(
                contractAddr: contractAddr,
                symbol: symbol,
                name: name,
                type: type,
                toAddr: toAddr,
                contactName: contactName,
                amount: amount,
                isKnown: isKnown
            )
        case .erc20Approve(let contractAddr, let symbol, let name, _, let spenderAddr, let spenderContact, let allowance, let isUnlimited, let isRevoke, let isKnown):
            erc20ApproveCard(
                contractAddr: contractAddr,
                symbol: symbol,
                name: name,
                spenderAddr: spenderAddr,
                spenderContact: spenderContact,
                allowance: allowance,
                isUnlimited: isUnlimited,
                isRevoke: isRevoke,
                isKnown: isKnown
            )

        case .nftApprovalForAll(let nftContract, let operatorAddr, let operatorContact, let isApproved):
            nftApprovalForAllCard(
                nftContract: nftContract,
                operatorAddr: operatorAddr,
                operatorContact: operatorContact,
                isApproved: isApproved
            )
        case .permit2Approve(let permit2Contract, let tokenContract, let symbol, _, _, let spenderAddr, let spenderContact, let allowance, let expirationText, let isUnlimited, let isRevoke, let isKnown):
            permit2ApproveCard(
                permit2Contract: permit2Contract,
                tokenContract: tokenContract,
                symbol: symbol,
                spenderAddr: spenderAddr,
                spenderContact: spenderContact,
                allowance: allowance,
                expirationText: expirationText,
                isUnlimited: isUnlimited,
                isRevoke: isRevoke,
                isKnown: isKnown
            )

        case .contractInteraction(let contractAddr, let contactName, let ethValue, let selector):
            contractInteractionCard(
                contractAddr: contractAddr,
                contactName: contactName,
                ethValue: ethValue,
                selector: selector
            )
        }
    }

    // 1. 原生资产转账卡片
    private func nativeTransferCard(toAddr: String, contactName: String?, ethAmount: String) -> some View {
        let symbol = DatastoreManager.shared.currentChain.symbol
        return cardContainer {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "diamond.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.indigo)
                    Text(i18n.intentSendNative)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textSecondary)
                }
                Text("- \(ethAmount) \(symbol)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentReceipt, address: toAddr, contactName: contactName)
            }
        }
    }

    // 异步解析期间的等高卡片占位
    private var loadingCard: some View {
        cardContainer {
            HStack(spacing: 8) {
                ThemedProgressView(size: 14)
                Text(i18n.intentParsing)
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.vertical, 24)
        }
    }

    // 2. ERC-20 代币转账卡片
    private func erc20TransferCard(
        contractAddr: String,
        symbol: String,
        name: String,
        type: TokenType,
        toAddr: String,
        contactName: String?,
        amount: String,
        isKnown: Bool
    ) -> some View {
        cardContainer {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: type == .stable ? "dollarsign.circle.fill" : "hexagon.fill")
                        .font(.caption2)
                        .foregroundStyle(type == .stable ? Color.green : theme.brandAccent)
                    Text(isKnown ? i18n.intentSendERC20Format(name) : i18n.intentUnkownERC20)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(isKnown ? theme.textSecondary : Color.orange)
                }
                Text("- \(amount) \(symbol)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(isKnown ? theme.textPrimary : Color.orange)
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentRealReceipt, address: toAddr, contactName: contactName)
                contractInfoRow(title: i18n.intentTokenContractFormat(symbol), address: contractAddr)
            }
        }
    }
    
    // 3. ERC-20 额度授权卡片
    private func erc20ApproveCard(
        contractAddr: String,
        symbol: String,
        name: String,
        spenderAddr: String,
        spenderContact: String?,
        allowance: String,
        isUnlimited: Bool,
        isRevoke: Bool,
        isKnown: Bool
    ) -> some View {
        cardContainer(borderColor: isUnlimited ? Color.red.opacity(0.45) : nil) {
            VStack(spacing: 6) {
                if isRevoke {
                    approveRevokeContent(title: i18n.intentRevokeHint, symbol)
                } else if isUnlimited {
                    approveUnlimitContent(title: i18n.intentUnlimitHint, symbol)
                } else {
                    approveLimitedContent(title: i18n.intentLimitedHint, symbol, allowance, isKnown)
                }
                if let onEdit = onEditAllowance {
                    Button(action: onEdit) {
                        HStack(spacing: 3) {
                            Image(systemName: "pencil")
                            Text(i18n.intentEditAllowanceConfirm)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.brandAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(theme.brandAccent.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentSpender, address: spenderAddr, contactName: spenderContact)
                contractInfoRow(title: i18n.intentApproveERC20Format(symbol), address: contractAddr)
            }
        }
    }

    @ViewBuilder
    private func approveRevokeContent(title: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.shield.fill")
                .font(.caption2)
                .foregroundStyle(Color.green)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(Color.green)
        }
        Text(i18n.intentRevokeFormat(symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(Color.green)
    }

    @ViewBuilder
    private func approveUnlimitContent(title: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.caption2)
                .foregroundStyle(Color.red)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(Color.red)
        }
        Text(i18n.intentUnlimitFormat(symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(Color.red)
    }

    @ViewBuilder
    private func approveLimitedContent(title: String, _ symbol: String, _ allowance: String, _ isKnown: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "key.fill")
                .font(.caption2)
                .foregroundStyle(Color.orange)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(Color.orange)
        }
        Text(i18n.intentAllowanceFormat(allowance, symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(isKnown ? theme.textPrimary : Color.orange)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    // 4. NFT 全系列授权卡片
    private func nftApprovalForAllCard(
        nftContract: String,
        operatorAddr: String,
        operatorContact: String?,
        isApproved: Bool
    ) -> some View {
        cardContainer {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: isApproved ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                        .font(.caption2)
                        .foregroundStyle(isApproved ? Color.orange : Color.green)
                    Text(isApproved ? i18n.intentNFTUnlimitHint : i18n.intentNFTRevokeHint)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(isApproved ? Color.orange : Color.green)
                }
                Text(isApproved ? i18n.intentNFTUnlimit : i18n.intentNFTRevoke)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(isApproved ? Color.orange : Color.green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentSpender, address: operatorAddr, contactName: operatorContact)
                contractInfoRow(title: i18n.intentNFTContract, address: nftContract)
            }
        }
    }

    // 5. Permit2 授权 / 撤销卡片
    private func permit2ApproveCard(
        permit2Contract: String,
        tokenContract: String,
        symbol: String,
        spenderAddr: String,
        spenderContact: String?,
        allowance: String,
        expirationText: String,
        isUnlimited: Bool,
        isRevoke: Bool,
        isKnown: Bool
    ) -> some View {
        cardContainer(borderColor: isUnlimited ? Color.red.opacity(0.45) : nil) {
            VStack(spacing: 6) {
                if isRevoke {
                    approveRevokeContent(title: i18n.intentPermit2RevokeHint, symbol)
                } else if isUnlimited {
                    approveUnlimitContent(title: i18n.intentPermit2UnlimitHint, symbol)
                } else {
                    approveLimitedContent(title: i18n.intentPermit2LimitedHint, symbol, allowance, isKnown)
                }
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: "授权对象 (Spender)", address: spenderAddr, contactName: spenderContact)
                contractInfoRow(title: "授权代币 (\(symbol))", address: tokenContract)

                HStack {
                    Text("有效期 (Expiration)")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(expirationText)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.textPrimary)
                }

                contractInfoRow(title: "Permit2 合约", address: permit2Contract)
            }
        }
    }

    // 6. 通用智能合约交互卡片
    private func contractInteractionCard(
        contractAddr: String,
        contactName: String?,
        ethValue: String,
        selector: String
    ) -> some View {
        let symbol = DatastoreManager.shared.currentChain.symbol
        return cardContainer {
            VStack(spacing: 6) {
                if simulationResult.state == .reverted {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark.octagon.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.red)
                        Text(i18n.intentSimulationFail)
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.red)
                    }
                    Text(simulationResult.revertReason ?? "Execute Revert")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(Color.red)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                } else if simulationResult.state == .success && !simulationResult.changes.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.caption2)
                            .foregroundStyle(Color.indigo)
                        Text(i18n.intentAssetChangesFormat(selector))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textSecondary)
                    }

                    VStack(spacing: 4) {
                        ForEach(simulationResult.changes) { item in
                            HStack(spacing: 6) {
                                Text("\(item.formattedDelta) \(item.displayTitle)")
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
                                    .foregroundStyle(item.isPositive ? Color.green : theme.textPrimary)

                                if item.isUnverified {
                                    Text(i18n.intentTokenUnverified)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(theme.textSecondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(theme.bgElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "cpu.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.indigo)
                        Text(i18n.intentCallContractFormat(selector))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Text(ethValue == "0" ? i18n.intentNoTransferFormat(symbol) : i18n.intentETHTransferFormat(ethValue, symbol))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                }
            }
            .padding(.vertical, 4)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentCallContract, address: contractAddr, contactName: contactName)
                simulationStatusRow
            }
        }
    }

    // 统一卡片容器与可复用子行
    @ViewBuilder
    private func cardContainer<Content: View>(
        borderColor: Color? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 12) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(theme.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor ?? theme.borderSubtle, lineWidth: 1)
        )
        .shadow(
            color: theme.isDark ? .clear : Color.black.opacity(0.03),
            radius: 6, x: 0, y: 2
        )
    }

    @ViewBuilder
    private var simulationStatusRow: some View {
        switch simulationResult.state {
        case .loading:
            HStack(spacing: 6) {
                ThemedProgressView(size: 11)
                Text(i18n.intentSimulateLoading)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.top, 2)
        case .success where simulationResult.changes.isEmpty:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Text(i18n.intentSimulateNoChanges)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.top, 2)
        case .estimated:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Text(i18n.intentSimualteEstimated)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.top, 2)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func recipientRow(title: String, address: String, contactName: String?) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let name = contactName {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 10))
                        Text(name)
                            .font(.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(Color.green)
                }
                Text("\(address.prefix(6))...\(address.suffix(4))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(contactName != nil ? theme.textSecondary : theme.textPrimary)
            }
        }
    }

    @ViewBuilder
    private func contractInfoRow(title: String, address: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text("\(address.prefix(6))...\(address.suffix(4))")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
        }
    }
}
