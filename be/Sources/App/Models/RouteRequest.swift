import Fluent
import Vapor

final class RouteRequest: Model, @unchecked Sendable {
    static let schema = "route_requests"

    @ID(key: .id)
    var id: UUID?

    @OptionalParent(key: "user_id")
    var user: User?

    @Parent(key: "origin_city_id")
    var originCity: City

    @Field(key: "categories")
    var categories: [String]

    @Field(key: "trip_days")
    var tripDays: Int

    @Field(key: "max_daily_travel_hours")
    var maxDailyTravelHours: Int

    @Field(key: "transport_modes")
    var transportModes: [String]

    @Field(key: "season")
    var season: String

    @Field(key: "travel_style")
    var travelStyle: String

    @Field(key: "is_round_trip")
    var isRoundTrip: Bool

    @Field(key: "request_hash")
    var requestHash: String

    @Field(key: "status")
    var status: String

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    @OptionalChild(for: \.$request)
    var builtRoute: Route?

    init() {}

    init(
        id: UUID? = nil,
        userID: User.IDValue?,
        originCityID: City.IDValue,
        categories: [String],
        tripDays: Int,
        maxDailyTravelHours: Int,
        transportModes: [String],
        season: String,
        travelStyle: String,
        isRoundTrip: Bool,
        requestHash: String,
        status: String
    ) {
        self.id = id
        if let userID {
            self.$user.id = userID
        }
        self.$originCity.id = originCityID
        self.categories = categories
        self.tripDays = tripDays
        self.maxDailyTravelHours = maxDailyTravelHours
        self.transportModes = transportModes
        self.season = season
        self.travelStyle = travelStyle
        self.isRoundTrip = isRoundTrip
        self.requestHash = requestHash
        self.status = status
    }
}
