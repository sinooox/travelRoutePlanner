import Fluent
import FluentSQL

/// Глобальный unique на `request_hash` ломал параллельные одинаковые запросы разных пользователей и давал гонки.
struct FixRouteRequestUniquePerUser: AsyncMigration {
    func prepare(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { return }
        try await sql.raw(
            """
            ALTER TABLE route_requests DROP CONSTRAINT IF EXISTS "uq:route_requests.request_hash"
            """
        ).run()
        try await sql.raw(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS uq_route_requests_user_id_request_hash
              ON route_requests (user_id, request_hash)
            """
        ).run()
    }

    func revert(on database: any Database) async throws {}
}
