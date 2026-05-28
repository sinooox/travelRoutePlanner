import Fluent

struct AddRouteSavedFlag: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Route.schema)
            .field("is_saved", .bool, .required, .sql(.default(false)))
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Route.schema)
            .deleteField("is_saved")
            .update()
    }
}
