import Foundation

enum RouteBookmarksStore {
    private static let key = "saved_route_ids"

    static func all() -> [UUID] {
        guard let raw = UserDefaults.standard.array(forKey: key) as? [String] else { return [] }
        return raw.compactMap(UUID.init(uuidString:))
    }

    static func contains(_ id: UUID) -> Bool {
        all().contains(id)
    }

    static func add(_ id: UUID) {
        var ids = all()
        if !ids.contains(id) { ids.append(id) }
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
    }

    static func remove(_ id: UUID) {
        let ids = all().filter { $0 != id }
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
    }
}
