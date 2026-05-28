import Fluent
import Vapor

final class CityEdge: Model, @unchecked Sendable {
    static let schema = "city_edges"

    final class IDValue: Fields, Hashable, @unchecked Sendable {
        @Parent(key: "from_city_id")
        var fromCity: City

        @Parent(key: "to_city_id")
        var toCity: City

        init() {}

        init(fromCityID: City.IDValue, toCityID: City.IDValue) {
            self.$fromCity.id = fromCityID
            self.$toCity.id = toCityID
        }

        static func == (lhs: IDValue, rhs: IDValue) -> Bool {
            lhs.$fromCity.id == rhs.$fromCity.id && lhs.$toCity.id == rhs.$toCity.id
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(self.$fromCity.id)
            hasher.combine(self.$toCity.id)
        }
    }

    @CompositeID
    var id: IDValue?

    @Field(key: "distance_km")
    var distanceKm: Double

    @Field(key: "travel_time_min")
    var travelTimeMin: Int

    @Field(key: "transport_modes")
    var transportModes: [String]

    @Field(key: "base_penalty")
    var basePenalty: Double

    init() {}

    init(
        fromCityID: City.IDValue,
        toCityID: City.IDValue,
        distanceKm: Double,
        travelTimeMin: Int,
        transportModes: [String],
        basePenalty: Double = 0
    ) {
        self.id = .init(fromCityID: fromCityID, toCityID: toCityID)
        self.distanceKm = distanceKm
        self.travelTimeMin = travelTimeMin
        self.transportModes = transportModes
        self.basePenalty = basePenalty
    }
}
