import Fluent

struct CreateCityEdge: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(CityEdge.schema)
            .field("from_city_id", .int64, .required, .references(City.schema, "id", onDelete: .cascade))
            .field("to_city_id", .int64, .required, .references(City.schema, "id", onDelete: .cascade))
            .field("distance_km", .double, .required)
            .field("travel_time_min", .int32, .required)
            .field("transport_modes", .array(of: .string), .required)
            .field("base_penalty", .double, .required)
            .compositeIdentifier(over: "from_city_id", "to_city_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(CityEdge.schema).delete()
    }
}
