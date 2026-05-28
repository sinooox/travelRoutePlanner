import Fluent
import FluentSQL

struct CreateRoute: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Route.schema)
            .id()
            .field("request_id", .uuid, .required, .references(RouteRequest.schema, .id, onDelete: .cascade))
            .field("user_id", .uuid, .references(User.schema, .id, onDelete: .setNull))
            .field("total_score", .double, .required)
            .field("total_travel_time_min", .int32, .required)
            .field("total_days", .int32, .required)
            .field("summary", .json, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime, .required)
            .unique(on: "request_id")
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_routes_user_id ON routes (user_id)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Route.schema).delete()
    }
}
