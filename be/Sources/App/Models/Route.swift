import Fluent
import Vapor

final class Route: Model, @unchecked Sendable {
    static let schema = "routes"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "request_id")
    var request: RouteRequest

    @OptionalParent(key: "user_id")
    var user: User?

    @Field(key: "total_score")
    var totalScore: Double

    @Field(key: "total_travel_time_min")
    var totalTravelTimeMin: Int

    @Field(key: "total_days")
    var totalDays: Int

    @Field(key: "summary")
    var summary: RouteSummaryJSON

    @Field(key: "is_saved")
    var isSaved: Bool

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    @Children(for: \.$route)
    var days: [RouteDay]

    @Children(for: \.$route)
    var segments: [RouteSegment]

    init() {}

    init(
        id: UUID? = nil,
        requestID: RouteRequest.IDValue,
        userID: User.IDValue?,
        totalScore: Double,
        totalTravelTimeMin: Int,
        totalDays: Int,
        summary: RouteSummaryJSON,
        isSaved: Bool = false
    ) {
        self.id = id
        self.$request.id = requestID
        if let userID {
            self.$user.id = userID
        }
        self.totalScore = totalScore
        self.totalTravelTimeMin = totalTravelTimeMin
        self.totalDays = totalDays
        self.summary = summary
        self.isSaved = isSaved
    }
}

struct RouteSummaryJSON: Codable, Sendable {
    var cityOrder: [Int64]
    var algorithmVersion: String
    /// Сводка маршрута для пользователя (читаемая строка).
    var explanation: String?
    /// Доля POI, релевантных выбранным интересам, среди всех POI рассмотренных городов [0..1].
    var coverage: Double?
    /// Машинно-читаемые предупреждения построения.
    var warnings: [SummaryWarning]?

    init(
        cityOrder: [Int64],
        algorithmVersion: String,
        explanation: String? = nil,
        coverage: Double? = nil,
        warnings: [SummaryWarning]? = nil
    ) {
        self.cityOrder = cityOrder
        self.algorithmVersion = algorithmVersion
        self.explanation = explanation
        self.coverage = coverage
        self.warnings = warnings
    }
}

struct SummaryWarning: Codable, Sendable, Hashable {
    var code: String
    var message: String
}
