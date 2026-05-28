import Fluent
import Vapor

final class RouteDay: Model, @unchecked Sendable {
    static let schema = "route_days"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "route_id")
    var route: Route

    @Field(key: "day_index")
    var dayIndex: Int

    @Parent(key: "city_id")
    var city: City

    @Field(key: "stay_hours")
    var stayHours: Int

    @OptionalField(key: "start_time")
    var startTime: String?

    @OptionalField(key: "end_time")
    var endTime: String?

    @OptionalField(key: "notes")
    var notes: String?

    @Children(for: \.$routeDay)
    var pois: [RouteDayPOI]

    init() {}

    init(
        id: UUID? = nil,
        routeID: Route.IDValue,
        dayIndex: Int,
        cityID: City.IDValue,
        stayHours: Int,
        startTime: String? = nil,
        endTime: String? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.$route.id = routeID
        self.dayIndex = dayIndex
        self.$city.id = cityID
        self.stayHours = stayHours
        self.startTime = startTime
        self.endTime = endTime
        self.notes = notes
    }
}
