import Fluent
import Vapor

final class RouteDayPOI: Model, @unchecked Sendable {
    static let schema = "route_day_pois"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "route_day_id")
    var routeDay: RouteDay

    @Parent(key: "poi_id")
    var poi: POI

    @Field(key: "sort_order")
    var sortOrder: Int

    @OptionalField(key: "visit_start_time")
    var visitStartTime: String?

    @OptionalField(key: "visit_end_time")
    var visitEndTime: String?

    init() {}

    init(
        id: UUID? = nil,
        routeDayID: RouteDay.IDValue,
        poiID: POI.IDValue,
        sortOrder: Int,
        visitStartTime: String? = nil,
        visitEndTime: String? = nil
    ) {
        self.id = id
        self.$routeDay.id = routeDayID
        self.$poi.id = poiID
        self.sortOrder = sortOrder
        self.visitStartTime = visitStartTime
        self.visitEndTime = visitEndTime
    }
}
