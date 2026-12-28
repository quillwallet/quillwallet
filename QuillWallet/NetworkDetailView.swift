import SwiftUI

struct NetworkDetailView: View {
    @Binding var isPresented: Bool
    let existingChain: ChainConfig?
    
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var datastore = DatastoreManager.shared

    @State private var name: String = ""
    @State private var rpcURL: String = ""
    @State private var chainIdText: String = ""
    @State private var symbol: String = "ETH"

    @State private var isProbingRPC: Bool = false
    @State private var validationError: String? = nil
    @State private var showDeleteConfirm: Bool = false

    private var isEditing: Bool { existingChain != nil }
    private var canDelete: Bool { isEditing && datastore.chains.count > 1 }

    var body: some View {
        VStack(spacing: 0) {
            // 1. 顶部导航栏
            HStack {
                Button(action: closePage) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(i18n.appNavBack)
                    }
                }
                .buttonStyle(.borderless)

                Spacer()
                Text(isEditing ? i18n.networkTitleDetail : i18n.networkTitleAdd).font(.headline)
                Spacer()

                if canDelete {
                    Button(action: {
                        showDeleteConfirm = true
                    }) {
                        Image(systemName: "trash")
                            .font(.subheadline)
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.borderless)
                    .help(i18n.networkDelete)
                } else {
                    Text(i18n.appNavBack).hidden()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.secondary.opacity(0.05))

            Divider()

            // 2. 主体内容区
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    networkFormCard

                    if let validationError = validationError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(validationError)
                                .lineLimit(2)
                            Spacer()
                        }
                        .font(.caption2)
                        .foregroundColor(.red)
                        .padding(.horizontal, 4)
                    }

                    saveButton
                }
                .padding(16)
            }
        }
        .onAppear {
            if let existing = existingChain {
                name = existing.name
                rpcURL = existing.rpcURL
                chainIdText = String(existing.chainId)
                symbol = existing.symbol
            }
        }
        .alert(i18n.networkDeleteAlertTitle, isPresented: $showDeleteConfirm) {
            Button(i18n.appCancel, role: .cancel) {}
            Button(i18n.networkDeleteConfirm, role: .destructive) {
                performDelete()
            }
        } message: {
            Text(i18n.networkDeleteAlertFormat(name))
        }
    }

    // - 键值分组表单卡片
    private var networkFormCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text(i18n.networkNameHint)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                TextField(i18n.networkNameInputHint, text: $name)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 165)
            }
            .padding(12)

            Divider().padding(.horizontal, 12)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(i18n.networkRPCHint)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(action: probeChainIDFromRPC) {
                        if isProbingRPC {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.75)
                        } else {
                            HStack(spacing: 3) {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                                Text(i18n.networkDetectID)
                            }
                            .font(.caption2)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(rpcURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isProbingRPC)
                }

                TextField("https://...", text: $rpcURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.caption, design: .monospaced))
            }
            .padding(12)

            Divider().padding(.horizontal, 12)

            HStack {
                Text(i18n.networkChainHint)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                TextField(i18n.networkChainInputHint, text: $chainIdText)
                    .textFieldStyle(.plain)
                    .font(.system(.subheadline, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .foregroundColor(isEditing ? .secondary : .primary)
                    .disabled(isEditing)
                    .frame(maxWidth: 140)
            }
            .padding(12)

            Divider().padding(.horizontal, 12)

            HStack {
                Text(i18n.networkSymbolHint)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                TextField("ETH", text: $symbol)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }
            .padding(12)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var saveButton: some View {
        Button(action: submitForm) {
            Text(isEditing ? i18n.networkSave : i18n.networkAdd)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    // - 内部持久化操作

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }

    private func submitForm() {
        validationError = nil

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRPC = rpcURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        guard !cleanName.isEmpty else {
            validationError = i18n.networkNameWarn
            return
        }
        guard let url = URL(string: cleanRPC), url.scheme == "http" || url.scheme == "https" else {
            validationError = i18n.networkRPCWarn
            return
        }
        guard let parsedChainId = Int(chainIdText.trimmingCharacters(in: .whitespacesAndNewlines)), parsedChainId > 0 else {
            validationError = i18n.networkChainIdWarn
            return
        }
        guard !cleanSymbol.isEmpty else {
            validationError = i18n.networkSymbolWarn
            return
        }

        if !isEditing && datastore.chains.contains(where: { $0.chainId == parsedChainId }) {
            validationError = i18n.networkChainExistFormat(Int(parsedChainId))
            return
        }

        let config = ChainConfig(
            chainId: parsedChainId,
            name: cleanName,
            symbol: cleanSymbol,
            rpcURL: cleanRPC
        )
        
        datastore.upsertChain(config)
        closePage()
    }

    private func performDelete() {
        guard let targetId = existingChain?.chainId else { return }
        datastore.deleteChain(chainId: targetId)
        closePage()
    }

    private func probeChainIDFromRPC() {
        validationError = nil
        let cleanRPC = rpcURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: cleanRPC), url.scheme == "http" || url.scheme == "https" else {
            validationError = i18n.networkRPCWarn
            return
        }

        isProbingRPC = true
        Task {
            defer {
                Task { @MainActor in isProbingRPC = false }
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 6

            let body: [String: Any] = [
                "jsonrpc": "2.0",
                "id": 1,
                "method": "eth_chainId",
                "params": []
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)

            do {
                let (data, _) = try await URLSession.shared.data(for: request)
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let hexID = json["result"] as? String {
                    let cleanHex = hexID.lowercased().replacingOccurrences(of: "0x", with: "")
                    if let decimalID = Int(cleanHex, radix: 16) {
                        await MainActor.run {
                            if !isEditing {
                                chainIdText = String(decimalID)
                            } else if String(decimalID) != chainIdText {
                                validationError = i18n.networkChainMismatchFormat(String(decimalID), chainIdText)
                            }
                        }
                        return
                    }
                    }
                    await MainActor.run {
                        validationError = i18n.networkUnresolvedWarn
                    }
            } catch {
                    await MainActor.run {
                        validationError = i18n.networkConnectFailFormat(error.localizedDescription)
                    }
            }
        }
    }
}
