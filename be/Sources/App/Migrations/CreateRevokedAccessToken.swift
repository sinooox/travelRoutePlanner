import Fluent

struct CreateRevokedAccessToken: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RevokedAccessToken.schema)
            .id()
            .field("expires_at", .datetime, .required)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RevokedAccessToken.schema).delete()
    }
}
