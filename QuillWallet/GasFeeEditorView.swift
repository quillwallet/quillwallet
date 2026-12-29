import SwiftUI

struct GasFeeEditorView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @Binding var isPresented: Bool
    let gasProvider: GasFeeProvider
    let initialOption: GasFeeOption
    let initialGasLimit: UInt64
    let onSave: (_ option: GasFeeOption, _ maxFeeGwei: Double, _ priorityFeeGwei: Double, _ gasLimit: UInt64) -> Void

    @State private var selectedOption: GasFeeOption = .normal
    @State private var draftMaxFee: String = ""
    @State private var draftPriorityFee: String = ""
    @State private var draftGasLimit: String = ""
    @State private var errorMsg: String?

    private var activeTier: GasFeeRate {
        return gasProvider.getGas(selectedOption)
    }

    private var previewMaxETH: String {
        let limit = Double(draftGasLimit) ?? Double(initialGasLimit > 0 ? initialGasLimit : 21000)
        guard activeTier.maxFeeGwei >= 0, limit > 0 else { return "-- ETH" }
        let symbol = DatastoreManager.shared.currentChain.symbol
        return String(format: "%.6f %@", (activeTier.maxFeeGwei * limit) / 1e9, symbol)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .transition(.opacity)
                .onTapGesture { close() }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(i18n.gasEIP1559, systemImage: "flame.fill")
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.orange)
                    Spacer()
                }
                
                ThemedSegmentedPicker(
                    options: GasFeeOption.allCases.map { ($0.rawValue, $0) },
                    selection: Binding(
                        get: { selectedOption },
                        set: { newOpt in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedOption = newOpt
                            }
                        }
                    )
                )
                
                if selectedOption == .custom {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(i18n.gasMaxFeeHint)
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text("Gwei")
                                .font(.caption2)
                                .foregroundStyle(theme.textSecondary)
                        }
                        ThemedTextField(
                            placeholder: i18n.gasMaxFeeInputHint,
                            text: $draftMaxFee,
                            font: .system(.caption, design: .monospaced)
                        )
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(i18n.gasTipHint)
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text("Gwei")
                                .font(.caption2)
                                .foregroundStyle(theme.textSecondary)
                        }
                        ThemedTextField(
                            placeholder: i18n.gasTipInputHint,
                            text: $draftPriorityFee,
                            font: .system(.caption, design: .monospaced)
                        )
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(i18n.gasLimitHint)
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text(i18n.gasLimitMin)
                                .font(.caption2)
                                .foregroundStyle(theme.textSecondary)
                        }
                        ThemedTextField(
                            placeholder: i18n.gasLimitInputHint,
                            text: $draftGasLimit,
                            font: .system(.caption, design: .monospaced)
                        )
                    }
                } else {
                    VStack(spacing: 8) {
                        HStack {
                            Text(i18n.gasIncludePriority)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(selectedOption == .fast ?
                                 i18n.gasFastIncludeFormat(activeTier.tier) :
                                    i18n.gasNormalIncludeFormat(activeTier.tier))
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(theme.textPrimary)
                        }
                        
                        Rectangle()
                            .fill(theme.divider)
                            .frame(height: 1)
                        
                        HStack {
                            Text(i18n.gasMaxFeeHint)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(String(format: "%.4f Gwei", activeTier.maxFeeGwei))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                        }
                        
                        HStack {
                            Text(i18n.gasTipHint)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(String(format: "%.4f Gwei", activeTier.priorityFeeGwei))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                        }
                        
                        HStack {
                            Text(i18n.gasLimitHint)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(draftGasLimit)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                        }
                    }
                    .padding(10)
                    .background(theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme.borderSubtle, lineWidth: 1)
                    )
                }
                
                HStack {
                    Text(i18n.gasMAxFeeCap)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(previewMaxETH)
                        .font(.system(.caption, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: 1)
                )

                if let err = errorMsg {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                }

                HStack(spacing: 10) {
                    Button(action: close) {
                        Text(i18n.appCancel)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))

                    Button(action: handleSave) {
                        Text(i18n.gasSaveApply)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                }
                .padding(.top, 2)
            }
            .padding(16)
            .frame(width: 288)
            .popoverCardStyle(cornerRadius: 14)
            .transition(.scale(scale: 0.7).combined(with: .opacity))
        }
        .onAppear {
            selectedOption = initialOption
            draftGasLimit = initialGasLimit > 0 ? "\(initialGasLimit)" : "21000"

            var customRate = gasProvider.getGas(.custom)
            if customRate.priorityFeeGwei == 0 {
                customRate = gasProvider.getGas(.normal)
            }
            draftMaxFee = customRate.maxFeeGwei > 0 ? String(format: "%.4f", customRate.maxFeeGwei) : ""
            draftPriorityFee = customRate.priorityFeeGwei > 0 ? String(format: "%.4f", customRate.priorityFeeGwei) : ""
        }
    }

    private func handleSave() {
        if selectedOption == .custom {
            guard let customRate = userInputGasRate() else { return }
            gasProvider.updateCustomTier(maxFeeGwei: customRate.maxFeeGwei, maxPriorityFeeGwei: customRate.priorityFeeGwei)
        }

        errorMsg = nil
        let maxF = activeTier.maxFeeGwei
        let prioF = activeTier.priorityFeeGwei

        guard maxF > 0 else {
            errorMsg = i18n.gasMaxFeeWarn
            return
        }
        guard prioF >= 0 else {
            errorMsg = i18n.gasTipWarn
            return
        }
        guard maxF >= prioF else {
            errorMsg = i18n.gasTipExceedWarn
            return
        }
        guard let limit = UInt64(draftGasLimit), limit >= 21000 else {
            errorMsg = i18n.gasLimitWarn
            return
        }

        onSave(selectedOption, maxF, prioF, limit)
        close()
    }

    private func close() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isPresented = false
        }
    }

    private func userInputGasRate() -> GasFeeRate? {
        let cleanMax = draftMaxFee.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPrio = draftPriorityFee.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let parsedMax = Double(cleanMax), parsedMax > 0 else {
            errorMsg = i18n.gasMaxFeeWarn
            return nil
        }
        guard let parsedPrio = Double(cleanPrio), parsedPrio >= 0 else {
            errorMsg = i18n.gasTipWarn
            return nil
        }
        guard parsedMax >= parsedPrio else {
            errorMsg = i18n.gasTipExceedWarn
            return nil
        }
        return GasFeeRate(maxFeeGwei: parsedMax, priorityFeeGwei: parsedPrio)
    }
}

