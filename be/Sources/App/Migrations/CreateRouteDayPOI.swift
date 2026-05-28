import Fluent
import FluentSQL

struct CreateRouteDayPOI: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RouteDayPOI.schema)
            .id()
            .field("route_day_id", .uuid, .required, .references(RouteDay.schema, .id, onDelete: .cascade))
            .field("poi_id", .int64, .required, .references(POI.schema, "id"))
            .field("sort_order", .int32, .required)
            .field("visit_start_time", .string)
            .field("visit_end_time", .string)
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_route_day_pois_day_sort
                ON route_day_pois (route_day_id, sort_order)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RouteDayPOI.schema).delete()
    }
}
