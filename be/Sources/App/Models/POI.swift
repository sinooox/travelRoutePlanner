import Fluent
import Vapor

final class POI: Model, @unchecked Sendable {
    static let schema = "pois"

    @ID(custom: "id", generatedBy: .database)
    var id: Int64?

    @Parent(key: "city_id")
    var city: City

    @Field(key: "name")
    var name: String

    @OptionalField(key: "description")
    var description: String?

    @OptionalField(key: "address")
    var address: String?

    @OptionalField(key: "image_url")
    var imageURL: String?

    @Field(key: "lat")
    var lat: Double

    @Field(key: "lon")
    var lon: Double

    @Field(key: "weight")
    var weight: Double

    @Field(key: "popularity")
    var popularity: Double

    @Field(key: "visit_duration_min")
    var visitDurationMin: Int

    @OptionalField(key: "opening_hours")
    var openingHours: OpeningHoursJSON?

    @OptionalField(key: "seasonality")
    var seasonality: SeasonalityJSON?

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    @Siblings(through: POICategoryLink.self, from: \.$id.$poi, to: \.$id.$category)
    var categories: [POICategory]

    init() {}

    init(
        id: Int64? = nil,
        cityID: City.IDValue,
        name: String,
        description: String? = nil,
        address: String? = nil,
        imageURL: String? = nil,
        lat: Double,
        lon: Double,
        weight: Double = 1,
        popularity: Double = 0,
        visitDurationMin: Int = 60,
        openingHours: OpeningHoursJSON? = nil,
        seasonality: SeasonalityJSON? = nil
    ) {
        self.id = id
        self.$city.id = cityID
        self.name = name
        self.description = description
        self.address = address
        self.imageURL = imageURL
        self.lat = lat
        self.lon = lon
        self.weight = weight
        self.popularity = popularity
        self.visitDurationMin = visitDurationMin
        self.openingHours = openingHours
        self.seasonality = seasonality
    }
}

struct OpeningHoursJSON: Codable, Sendable {}

struct SeasonalityJSON: Codable, Sendable {
    var summer: Double?
    var autumn: Double?
    var winter: Double?
    var spring: Double?
}

extension SeasonalityJSON {
    func asPlannerFactors() -> RoutePlanner.SeasonalityFactors {
        RoutePlanner.SeasonalityFactors(
            summer: summer,
            autumn: autumn,
            winter: winter,
            spring: spring
        )
    }
}
