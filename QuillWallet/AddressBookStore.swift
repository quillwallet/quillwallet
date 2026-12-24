import Foundation

// 将地址簿所有增删改查逻辑作为 DatastoreManager 的独立扩展，持久化到同一个 store.json 中
extension DatastoreManager {
    
    // 增：添加新的联系人
    func addContact(name: String, address: String) throws {
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, cleanAddr.hasPrefix("0x"), cleanAddr.count == 42 else {
            throw NSError(domain: "AddressBook", code: -2, userInfo: [NSLocalizedDescriptionKey: "请输入有效的 42 位以太坊地址"])
        }
        guard !contacts.contains(where: { $0.address.lowercased() == cleanAddr.lowercased() }) else {
            throw NSError(domain: "AddressBook", code: -3, userInfo: [NSLocalizedDescriptionKey: "该地址已存在于地址簿中"])
        }
        
        // save to disk
        contacts.append(ContactItem(name: cleanName, address: cleanAddr))
        try saveToDisk()
    }
    
    /// 改：修改已有联系人的名称
    func updateContact(id: String, name: String) throws {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            throw NSError(domain: "AddressBook", code: -1, userInfo: [NSLocalizedDescriptionKey: "联系人名称不能为空"])
        }
        guard let index = contacts.firstIndex(where: { $0.id == id }) else {
            throw NSError(domain: "AddressBook", code: -4, userInfo: [NSLocalizedDescriptionKey: "未找到该联系人"])
        }
        // 只能更新名字!
        // 不能更新地址!
        contacts[index].name = cleanName
        try saveToDisk()
    }

    /// 删：移除指定联系人
    func removeContact(id: String) throws {
        contacts.removeAll { $0.id == id }
        try saveToDisk()
    }

    /// 查：根据地址匹配联系人备注（用于交易确认页或主页反查白名单标签）
    func getContactName(forAddress address: String) -> String? {
        let target = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return contacts.first(where: { $0.address.lowercased() == target })?.name
    }
}

