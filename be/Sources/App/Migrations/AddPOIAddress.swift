import Fluent

struct AddPOIAddress: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(POI.schema)
            .field("address", .string)
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(POI.schema)
            .deleteField("address")
            .update()
    }
}
