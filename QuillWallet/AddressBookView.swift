import SwiftUI

struct AddressBookView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var book = DatastoreManager.shared
    @Binding var selectedAddress: String
    @Binding var isPresented: Bool

    @State private var showEditorModal: Bool = false
    @State private var editingContact: ContactItem? = nil
    
    // PickerMode：return selected item and close
    // current page
    var isPickerMode: Bool = true

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // 1. 统一的二级页面顶部导航栏
                HStack {
                    Button(action: closePage) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text(i18n.appNavBack)
                        }
                    }
                    .buttonStyle(.borderless)

                    Spacer()

                    Text(i18n.contactTitle).font(.headline)

                    Spacer()

                    // 右侧放置“添加”按钮，点击直接拉起新建弹窗
                    Button(action: {
                        editingContact = nil
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showEditorModal = true
                        }
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.subheadline)
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.borderless)
                    .help(i18n.contactAdd)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.secondary.opacity(0.05))

                Divider()

                // 2. 联系人卡片列表区（占满剩余完整高度）
                if book.contacts.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "person.text.rectangle")
                            .font(.system(size: 36))
                            .foregroundColor(.secondary.opacity(0.6))
                        Text(i18n.contactEmptyHint)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Button(i18n.contactAddFistHint) {
                            editingContact = nil
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showEditorModal = true
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(book.contacts) { item in
                                ContactCardRow(
                                    item: item,
                                    isSelected: selectedAddress.lowercased() == item.address.lowercased(),
                                    onSelect: {
                                        selectedAddress = item.address
                                        if isPickerMode {
                                            closePage()
                                        }
                                    },
                                    onEdit: {
                                        editingContact = item
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            showEditorModal = true
                                        }
                                    }
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }

            // 3. 居中新建 / 编辑联系人弹窗（编辑模式下右上角带直接删除按钮）
            if showEditorModal {
                ContactEditorOverlayView(
                    editingContact: editingContact,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showEditorModal = false
                            editingContact = nil
                        }
                    },
                    onDelete: { target in
                        withAnimation {
                            try? book.removeContact(id: target.id)
                        }
                    }
                )
                .zIndex(10)
            }
        }
    }

    // MARK: - 交互逻辑

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

// 单条联系人独立卡片组件
private struct ContactCardRow: View {
    let item: ContactItem
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void

    @State private var isCopied = false

    var body: some View {
        HStack(spacing: 10) {
            // 左侧头像首字母圆徽章
            Circle()
                .fill(isSelected ? Color.accentColor : Color.accentColor.opacity(0.15))
                .frame(width: 34, height: 34)
                .overlay(
                    Text(String(item.name.prefix(1)).uppercased())
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(isSelected ? .white : .accentColor)
                )

            // 中间备注名与缩略地址（点击整块区域直接选中填入转账框）
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    if isSelected {
                        Text(I18n.shared.contactSelected)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.12))
                            .cornerRadius(4)
                    }
                }
                Text("\(item.address.prefix(8))...\(item.address.suffix(6))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect()
            }

            // 右侧快捷操作：复制与编辑（彻底隔离删除防误触）
            HStack(spacing: 8) {
                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.address, forType: .string)
                    withAnimation { isCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { isCopied = false }
                    }
                }) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                        .foregroundColor(isCopied ? .green : .secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.secondary.opacity(0.08))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help(I18n.shared.appCopyAddress)

                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.secondary.opacity(0.08))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help(I18n.shared.contactEdit)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

// 独立新建 / 编辑联系人居中弹窗
private struct ContactEditorOverlayView: View {
    let editingContact: ContactItem?
    let onDismiss: () -> Void
    var onDelete: ((ContactItem) -> Void)? = nil

    @ObservedObject private var i18n = I18n.shared
    @ObservedObject var book = DatastoreManager.shared
    @State private var nameInput: String = ""
    @State private var addressInput: String = ""
    @State private var errorMsg: String? = nil

    var body: some View {
        ZStack {
            // 1. 半透明背景遮罩（点击空白关闭）
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            // 2. 居中弹窗卡片
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(editingContact == nil ? i18n.contactAdd : i18n.contactEdit)
                        .font(.headline)

                    Spacer()

                    // 右上角：编辑模式下直接显示删除按钮（新建模式下隐藏）
                    if let target = editingContact {
                        Button(action: {
                            onDelete?(target)
                            onDismiss()
                        }) {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundColor(.red)
                                .frame(width: 24, height: 24)
                                .background(Color.red.opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(i18n.contactDelete)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(i18n.contactNameHint)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField(i18n.contactNameInputHint, text: $nameInput)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(i18n.contactAddressHint)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("0x...", text: $addressInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.caption, design: .monospaced))
                }

                if let err = errorMsg {
                    Text(err)
                        .font(.caption2)
                        .foregroundColor(.red)
                }

                HStack(spacing: 10) {
                    Button(i18n.appCancel, action: onDismiss)
                        .frame(maxWidth: .infinity)

                    Button(i18n.appSave, action: handleSave)
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .disabled(nameInput.trimmingCharacters(in: .whitespaces).isEmpty || addressInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.top, 4)
            }
            .padding(16)
            .frame(width: 280)
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(12)
        }
        .onAppear {
            if let contact = editingContact {
                nameInput = contact.name
                addressInput = contact.address
            }
        }
    }

    private func handleSave() {
        errorMsg = nil
        do {
            if let target = editingContact {
                try book.updateContact(id: target.id, name: nameInput)
            } else {
                try book.addContact(name: nameInput, address: addressInput)
            }
            onDismiss()
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

