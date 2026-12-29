import SwiftUI

struct AddressBookView: View {
    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var book = DatastoreManager.shared
    @Binding var selectedAddress: String
    @Binding var isPresented: Bool

    @State private var showEditorModal: Bool = false
    @State private var editingContact: ContactItem? = nil

    var isPickerMode: Bool = true

    var body: some View {
        ZStack {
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

                    Text(i18n.contactTitle)
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)

                    Spacer()

                    Button(action: {
                        editingContact = nil
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showEditorModal = true
                        }
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(theme.brandAccent)
                    }
                    .buttonStyle(IconHoverButtonStyle(padding: 2))
                    .help(i18n.contactAdd)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(theme.bgSurface.opacity(0.6))

                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)

                // 2. 联系人一体式分组列表区
                if book.contacts.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "person.text.rectangle")
                            .font(.system(size: 36))
                            .foregroundStyle(theme.textSecondary.opacity(0.5))
                        Text(i18n.contactEmptyHint)
                            .font(.subheadline)
                            .foregroundStyle(theme.textSecondary)
                        Button(action: {
                            editingContact = nil
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showEditorModal = true
                            }
                        }) {
                            Text(i18n.contactAddFistHint)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                    }
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        AdaptiveCard(padding: 4, cornerRadius: 12) {
                            VStack(spacing: 0) {
                                ForEach(Array(book.contacts.enumerated()), id: \.element.id) { index, item in
                                    ContactGroupedRow(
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

                                    if index < book.contacts.count - 1 {
                                        Rectangle()
                                            .fill(theme.divider)
                                            .frame(height: 1)
                                            .padding(.leading, 52)
                                            .padding(.trailing, 8)
                                    }
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }

            // 3. 居中新建 / 编辑联系人弹窗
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
        .background(theme.bgCanvas)
        .ignoresSafeArea(.container, edges: .top)
    }

    private func closePage() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isPresented = false
        }
    }
}

// 一体式分组列表单行联系人组件（整行 hover 与右侧按钮 hover 完全独立）
private struct ContactGroupedRow: View {
    @ObservedObject private var theme = ThemeManager.shared
    let item: ContactItem
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void

    @State private var isCopied = false
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            // 左侧头像首字母圆徽章
            Circle()
                .fill(isSelected ? theme.brandAccent : theme.brandAccent.opacity(0.14))
                .frame(width: 32, height: 32)
                .overlay(
                    Text(String(item.name.prefix(1)).uppercased())
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(isSelected ? Color.white : theme.brandAccent)
                )

            // 中间备注名与缩略地址
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.textPrimary)

                    if isSelected {
                        Text(I18n.shared.contactSelected)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(theme.brandAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(theme.brandAccent.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }

                Text("\(item.address.prefix(8))...\(item.address.suffix(6))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect()
            }

            // 右侧快捷操作：各自独立响应 hover
            HStack(spacing: 4) {
                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.address, forType: .string)
                    withAnimation { isCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { isCopied = false }
                    }
                }) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isCopied ? Color.green : theme.textSecondary)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 5))
                .help(I18n.shared.appCopyAddress)

                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(IconHoverButtonStyle(padding: 5))
                .help(I18n.shared.contactEdit)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? theme.bgHover : Color.clear)
        )
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

// 独立新建 / 编辑联系人居中弹窗
private struct ContactEditorOverlayView: View {
    let editingContact: ContactItem?
    let onDismiss: () -> Void
    var onDelete: ((ContactItem) -> Void)? = nil

    @ObservedObject private var i18n = I18n.shared
    @ObservedObject private var theme = ThemeManager.shared
    @ObservedObject var book = DatastoreManager.shared
    @State private var nameInput: String = ""
    @State private var addressInput: String = ""
    @State private var errorMsg: String? = nil

    private var isSaveDisabled: Bool {
        nameInput.trimmingCharacters(in: .whitespaces).isEmpty ||
        addressInput.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(editingContact == nil ? i18n.contactAdd : i18n.contactEdit)
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)

                    Spacer()

                    if let target = editingContact {
                        Button(action: {
                            onDelete?(target)
                            onDismiss()
                        }) {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(Color.red)
                                .frame(width: 24, height: 24)
                                .background(Color.red.opacity(0.12))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(i18n.contactDelete)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(i18n.contactNameHint)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    ThemedTextField(
                        placeholder: i18n.contactNameInputHint,
                        text: $nameInput
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(i18n.contactAddressHint)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    ThemedTextField(
                        placeholder: "0x...",
                        text: $addressInput,
                        font: .system(.caption, design: .monospaced)
                    )
                }

                if let err = errorMsg {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(Color.red)
                }

                HStack(spacing: 10) {
                    Button(action: onDismiss) {
                        Text(i18n.appCancel)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(SecondaryPillButtonStyle(cornerRadius: 8))

                    Button(action: handleSave) {
                        Text(i18n.appSave)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                    }
                    .buttonStyle(PrimaryButtonStyle(cornerRadius: 8))
                    .disabled(isSaveDisabled)
                    .opacity(isSaveDisabled ? 0.45 : 1.0)
                }
                .padding(.top, 4)
            }
            .padding(16)
            .frame(width: 280)
            .popoverCardStyle(cornerRadius: 12)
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
