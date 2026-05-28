import Fluent

struct AddRouteRequestRoundTrip: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RouteRequest.schema)
            .field("is_round_trip", .bool, .required, .sql(.default(false)))
            .update()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RouteRequest.schema)
            .deleteField("is_round_trip")
            .update()
    }
}
