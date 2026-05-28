import Fluent
import FluentSQL

struct CreateCity: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(City.schema)
            .field("id", .int64, .identifier(auto: true))
            .field("name", .string, .required)
            .field("country", .string, .required)
            .field("region", .string)
            .field("lat", .double, .required)
            .field("lon", .double, .required)
            .field("population", .int32)
            .field("transport_hub_score", .double, .required)
            .field("avg_stay_hours", .int32, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime, .required)
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_cities_country_region ON cities (country, region)
                """
            ).run()
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_cities_lat_lon ON cities (lat, lon)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(City.schema).delete()
    }
}
