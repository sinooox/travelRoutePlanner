import Fluent
import FluentSQL

struct CreatePOI: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(POI.schema)
            .field("id", .int64, .identifier(auto: true))
            .field("city_id", .int64, .required, .references(City.schema, "id", onDelete: .cascade))
            .field("name", .string, .required)
            .field("description", .string)
            .field("lat", .double, .required)
            .field("lon", .double, .required)
            .field("weight", .double, .required)
            .field("popularity", .double, .required)
            .field("visit_duration_min", .int32, .required)
            .field("opening_hours", .json)
            .field("seasonality", .json)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime, .required)
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_pois_city_id ON pois (city_id)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(POI.schema).delete()
    }
}
