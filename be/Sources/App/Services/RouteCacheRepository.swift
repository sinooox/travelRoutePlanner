import Fluent
import FluentSQL
import Foundation
import Vapor

/// Доступ к кэшу маршрутов через `route_requests.request_hash`.
/// Все методы атомарны на уровне отдельного запроса; гонку выгребает
/// `RouteBuildOrchestrator` через advisory-lock.
struct RouteCacheRepository: Sendable {
    /// Возвращает закэшированный билд, если он есть и принадлежит пользователю.
    func findCached(
        userId: UUID,
        requestHash: String,
        on db: any Database
    ) async throws -> (RouteRequest, Route)? {
        guard let req = try await RouteRequest.query(on: db)
            .filter(\.$user.$id == userId)
            .filter(\.$requestHash == requestHash)
            .with(\.$builtRoute)
            .first(),
            let route = req.builtRoute
        else {
            return nil
        }
        return (req, route)
    }

    /// Удаляет старые `RouteRequest`/`Route` с тем же hash.
    func dropCached(userId: UUID, requestHash: String, on db: any Database) async throws {
        guard let (req, route) = try await findCached(userId: userId, requestHash: requestHash, on: db) else {
            return
        }
        try await db.transaction { tdb in
            try await route.delete(on: tdb)
            try await req.delete(on: tdb)
        }
    }

    /// Берёт advisory-lock, гарантирующий, что никакая параллельная транзакция
    /// не строит маршрут для той же пары `(user_id, request_hash)`. Возвращает true,
    /// если БД поддерживает advisory lock (PostgreSQL); иначе noop+true (для тестовой in-memory БД).
    @discardableResult
    func acquireAdvisoryLock(
        userId: UUID,
        requestHash: String,
        on db: any Database
    ) async throws -> Bool {
        guard let sql = db as? any SQLDatabase else { return true }
        // Сворачиваем (user.uuid + hash) в два int4 ключа для pg_advisory_xact_lock(int, int).
        let key = "\(userId.uuidString):\(requestHash)"
        var hashValue = UInt64(2_166_136_261)
        for byte in key.utf8 {
            hashValue ^= UInt64(byte)
            hashValue &*= 16_777_619
        }
        let key1 = Int32(bitPattern: UInt32(truncatingIfNeeded: hashValue >> 32))
        let key2 = Int32(bitPattern: UInt32(truncatingIfNeeded: hashValue & 0xFFFF_FFFF))
        try await sql.raw("SELECT pg_advisory_xact_lock(\(bind: key1), \(bind: key2))").run()
        return true
    }
}
