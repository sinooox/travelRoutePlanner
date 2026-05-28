import Fluent
import Vapor

final class City: Model, @unchecked Sendable {
    static let schema = "cities"

    @ID(custom: "id", generatedBy: .database)
    var id: Int64?

    @Field(key: "name")
    var name: String

    @Field(key: "country")
    var country: String

    @OptionalField(key: "region")
    var region: String?

    @Field(key: "lat")
    var lat: Double

    @Field(key: "lon")
    var lon: Double

    @OptionalField(key: "population")
    var population: Int?

    @Field(key: "transport_hub_score")
    var transportHubScore: Double

    @Field(key: "avg_stay_hours")
    var avgStayHours: Int

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    @Children(for: \.$city)
    var pois: [POI]

    init() {}

    init(
        id: Int64? = nil,
        name: String,
        country: String,
        region: String? = nil,
        lat: Double,
        lon: Double,
        population: Int? = nil,
        transportHubScore: Double = 0,
        avgStayHours: Int = 6
    ) {
        self.id = id
        self.name = name
        self.country = country
        self.region = region
        self.lat = lat
        self.lon = lon
        self.population = population
        self.transportHubScore = transportHubScore
        self.avgStayHours = avgStayHours
    }
}
