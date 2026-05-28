import Fluent
import FluentSQL

struct CreateRouteDay: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RouteDay.schema)
            .id()
            .field("route_id", .uuid, .required, .references(Route.schema, .id, onDelete: .cascade))
            .field("day_index", .int32, .required)
            .field("city_id", .int64, .required, .references(City.schema, "id"))
            .field("stay_hours", .int32, .required)
            .field("start_time", .string)
            .field("end_time", .string)
            .field("notes", .string)
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE UNIQUE INDEX IF NOT EXISTS uq_route_days_route_day
                ON route_days (route_id, day_index)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RouteDay.schema).delete()
    }
}
