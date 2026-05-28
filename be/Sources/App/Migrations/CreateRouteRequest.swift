import Fluent
import FluentSQL

struct CreateRouteRequest: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RouteRequest.schema)
            .id()
            .field("user_id", .uuid, .references(User.schema, .id, onDelete: .setNull))
            .field("origin_city_id", .int64, .required, .references(City.schema, "id"))
            .field("categories", .array(of: .string), .required)
            .field("trip_days", .int32, .required)
            .field("max_daily_travel_hours", .int32, .required)
            .field("transport_modes", .array(of: .string), .required)
            .field("season", .string, .required)
            .field("travel_style", .string, .required)
            .field("request_hash", .string, .required)
            .field("status", .string, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime, .required)
            .unique(on: "user_id", "request_hash")
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_route_requests_user_id ON route_requests (user_id)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RouteRequest.schema).delete()
    }
}
