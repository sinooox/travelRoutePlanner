import Fluent
import Vapor

final class RouteSegment: Model, @unchecked Sendable {
    static let schema = "route_segments"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "route_id")
    var route: Route

    @Parent(key: "from_city_id")
    var fromCity: City

    @Parent(key: "to_city_id")
    var toCity: City

    @Field(key: "distance_km")
    var distanceKm: Double

    @Field(key: "travel_time_min")
    var travelTimeMin: Int

    @Field(key: "transport_mode")
    var transportMode: String

    init() {}

    init(
        id: UUID? = nil,
        routeID: Route.IDValue,
        fromCityID: City.IDValue,
        toCityID: City.IDValue,
        distanceKm: Double,
        travelTimeMin: Int,
        transportMode: String
    ) {
        self.id = id
        self.$route.id = routeID
        self.$fromCity.id = fromCityID
        self.$toCity.id = toCityID
        self.distanceKm = distanceKm
        self.travelTimeMin = travelTimeMin
        self.transportMode = transportMode
    }
}
