import SwiftUI

/// 单个交易意图的完整展示卡片（按意图类型拆分独立卡片，最外层单次 switch 分发）
struct TxIntentView: View {
    @ObservedObject private var i18n = I18n.shared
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
                        .foregroundColor(.indigo)
                    Text(i18n.intentSendNative)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                }
                Text("- \(ethAmount) \(symbol)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
            }
            .padding(.vertical, 4)
            
            Divider()
            
            VStack(spacing: 8) {
                recipientRow(title: i18n.intentReceipt, address: toAddr, contactName: contactName)
            }
        }
    }
    
    // 异步解析期间的等高卡片占位
    private var loadingCard: some View {
        cardContainer {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(i18n.intentParsing)
                    .font(.caption)
                    .foregroundColor(.secondary)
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
                        .foregroundColor(type == .stable ? .green : .accentColor)
                    Text(isKnown ? i18n.intentSendERC20Format(name) : i18n.intentUnkownERC20)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundColor(isKnown ? .secondary : .orange)
                }
                Text("- \(amount) \(symbol)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(isKnown ? .primary : .orange)
            }
            .padding(.vertical, 4)
            
            Divider()
            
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
        cardContainer(borderColor: isUnlimited ? Color.red.opacity(0.45) : Color.primary.opacity(0.08)) {
            VStack(spacing: 6) {
                if isRevoke {
                    approveRevokeContent(title: i18n.intentRevokeHint, symbol)
                } else
                if isUnlimited {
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
                        .foregroundColor(.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 4)
            
            Divider()
            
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
                .foregroundColor(.green)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.green)
        }
        Text(i18n.intentRevokeFormat(symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundColor(.green)
    }
    
    @ViewBuilder
    private func approveUnlimitContent(title: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.caption2)
                .foregroundColor(.red)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.red)
        }
        Text(i18n.intentUnlimitFormat(symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundColor(.red)
    }
    
    @ViewBuilder
    private func approveLimitedContent(title: String, _ symbol: String, _ allowance: String, _ isKnown: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "key.fill")
                .font(.caption2)
                .foregroundColor(.orange)
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.orange)
        }
        Text(i18n.intentAllowanceFormat(allowance, symbol))
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundColor(isKnown ? .primary : .orange)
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
        cardContainer(borderColor: Color.primary.opacity(0.08)) {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: isApproved ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                        .font(.caption2)
                        .foregroundColor(isApproved ? .orange : .green)
                    Text(isApproved ? i18n.intentNFTUnlimitHint : i18n.intentNFTRevokeHint)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundColor(isApproved ? .orange : .green)
                }
                Text(isApproved ? i18n.intentNFTUnlimit : i18n.intentNFTRevoke)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(isApproved ? .orange : .green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.vertical, 4)
            
            Divider()
            
            VStack(spacing: 8) {
                recipientRow(title: i18n.intentSpender, address: operatorAddr, contactName: operatorContact)
                contractInfoRow(title: i18n.intentNFTContract, address: nftContract)
            }
        }
    }
    
    // 6. Permit2 授权 / 撤销卡片 (0x87517c45)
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
        cardContainer(borderColor: isUnlimited ? Color.red.opacity(0.45) : Color.primary.opacity(0.08)) {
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

            Divider()

            VStack(spacing: 8) {
                recipientRow(title: "授权对象 (Spender)", address: spenderAddr, contactName: spenderContact)
                contractInfoRow(title: "授权代币 (\(symbol))", address: tokenContract)
                
                HStack {
                    Text("有效期 (Expiration)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(expirationText)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                }

                contractInfoRow(title: "Permit2 合约", address: permit2Contract)
            }
        }
    }
    
    // 5. 通用智能合约交互卡片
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
                            .foregroundColor(.red)
                        Text(i18n.intentSimulationFail)
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.red)
                    }
                    Text(simulationResult.revertReason ?? "Execute Revert")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                } else if simulationResult.state == .success && !simulationResult.changes.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.caption2)
                            .foregroundColor(.indigo)
                        Text(i18n.intentAssetChangesFormat(selector))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)
                    }

                    VStack(spacing: 4) {
                        ForEach(simulationResult.changes) { item in
                            HStack(spacing: 6) {
                                Text("\(item.formattedDelta) \(item.displayTitle)")
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
                                    .foregroundColor(item.isPositive ? .green : .primary)

                                if item.isUnverified {
                                    Text(i18n.intentTokenUnverified)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.secondary.opacity(0.12))
                                        .cornerRadius(4)
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "cpu.fill")
                            .font(.caption2)
                            .foregroundColor(.indigo)
                        Text(i18n.intentCallContractFormat(selector))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)
                    }
                    Text(ethValue == "0" ? i18n.intentNoTransferFormat(symbol) : i18n.intentETHTransferFormat(ethValue, symbol))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                }
            }
            .padding(.vertical, 4)

            Divider()

            VStack(spacing: 8) {
                recipientRow(title: i18n.intentCallContract, address: contractAddr, contactName: contactName)
                simulationStatusRow
            }
        }
    }

    // 统一卡片容器与可复用子行
    @ViewBuilder
    private func cardContainer<Content: View>(
        borderColor: Color = Color.primary.opacity(0.08),
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 12) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var simulationStatusRow: some View {
        switch simulationResult.state {
        case .loading:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                Text(i18n.intentSimulateLoading)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.top, 2)
        case .success where simulationResult.changes.isEmpty:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(i18n.intentSimulateNoChanges)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.top, 2)
        case .estimated:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(i18n.intentSimualteEstimated)
                    .font(.caption2)
                    .foregroundColor(.secondary)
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
                .foregroundColor(.secondary)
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
                    .foregroundColor(.green)
                }
                Text("\(address.prefix(6))...\(address.suffix(4))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(contactName != nil ? .secondary : .primary)
            }
        }
    }

    @ViewBuilder
    private func contractInfoRow(title: String, address: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text("\(address.prefix(6))...\(address.suffix(4))")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }
}

