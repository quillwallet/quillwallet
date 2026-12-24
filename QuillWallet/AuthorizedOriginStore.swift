import Foundation

extension DatastoreManager {
    

    /// 规范化 origin 字符串（统一小写并去除末尾斜杠，防止大小写导致重复授权）
    private func normalizeOrigin(_ origin: String) -> String {
        var clean = origin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean.hasSuffix("/") {
            clean.removeLast()
        }
        return clean
    }

    /// 查：判断某个 DApp 网站是否已获得连接授权
    func isOriginAuthorized(_ origin: String) -> Bool {
        let target = normalizeOrigin(origin)
        guard !target.isEmpty else { return false }
        return authorizedOrigins.contains(target)
    }

    /// 增：记录已授权的 DApp 网站并写入 store.json
    func authorizeOrigin(_ origin: String) {
        let target = normalizeOrigin(origin)
        guard !target.isEmpty, !authorizedOrigins.contains(target) else { return }

        authorizedOrigins.append(target)
        try? saveToDisk()
    }

    /// 删：撤销单个网站的授权（方便后续在设置页做“断开连接”管理）
    func revokeOrigin(_ origin: String) {
        let target = normalizeOrigin(origin)
        authorizedOrigins.removeAll { $0 == target }
        try? saveToDisk()
    }

    /// 删（全部）：一键断开所有已授权网站（紧急安全重置）
    func revokeAllOrigins() {
        authorizedOrigins.removeAll()
        try? saveToDisk()
    }
}

