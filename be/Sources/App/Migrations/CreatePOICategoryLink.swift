import Fluent
import FluentSQL

struct CreatePOICategoryLink: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(POICategoryLink.schema)
            .field("poi_id", .int64, .required, .references(POI.schema, "id", onDelete: .cascade))
            .field("category_id", .int64, .required, .references(POICategory.schema, "id", onDelete: .cascade))
            .compositeIdentifier(over: "poi_id", "category_id")
            .create()

        if let sql = database as? any SQLDatabase {
            try await sql.raw(
                """
                CREATE INDEX IF NOT EXISTS idx_poi_category_links_category_id
                ON poi_category_links (category_id)
                """
            ).run()
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(POICategoryLink.schema).delete()
    }
}
