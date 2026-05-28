import Fluent

struct CreateRouteSegment: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RouteSegment.schema)
            .id()
            .field("route_id", .uuid, .required, .references(Route.schema, .id, onDelete: .cascade))
            .field("from_city_id", .int64, .required, .references(City.schema, "id"))
            .field("to_city_id", .int64, .required, .references(City.schema, "id"))
            .field("distance_km", .double, .required)
            .field("travel_time_min", .int32, .required)
            .field("transport_mode", .string, .required)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RouteSegment.schema).delete()
    }
}
