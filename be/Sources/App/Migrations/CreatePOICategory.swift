import Fluent

struct CreatePOICategory: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(POICategory.schema)
            .field("id", .int64, .identifier(auto: true))
            .field("code", .string, .required)
            .field("name", .string, .required)
            .unique(on: "code")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(POICategory.schema).delete()
    }
}
