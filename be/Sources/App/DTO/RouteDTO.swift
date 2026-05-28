import Vapor

// MARK: - Build request

struct RouteBuildRequest: Content {
    var originCityId: Int64
    var categories: [String]
    var tripDays: Int
    var maxDailyTravelHours: Int
    var transportModes: [String]
    var season: String
    var travelStyle: String
    /// Если `true`, игнорируется кэш по `request_hash` для текущего пользователя:
    /// старый маршрут удаляется и строится заново.
    var forceRebuild: Bool
    var isRoundTrip: Bool

    enum CodingKeys: String, CodingKey {
        case originCityId = "origin_city_id"
        case categories
        case tripDays = "trip_days"
        case maxDailyTravelHours = "max_daily_travel_hours"
        case transportModes = "transport_modes"
        case season
        case travelStyle = "travel_style"
        case forceRebuild = "force_rebuild"
        case isRoundTrip = "is_round_trip"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        originCityId = try c.decode(Int64.self, forKey: .originCityId)
        categories = try c.decode([String].self, forKey: .categories)
        tripDays = try c.decode(Int.self, forKey: .tripDays)
        maxDailyTravelHours = try c.decode(Int.self, forKey: .maxDailyTravelHours)
        transportModes = try c.decode([String].self, forKey: .transportModes)
        season = try c.decode(String.self, forKey: .season)
        travelStyle = try c.decode(String.self, forKey: .travelStyle)
        forceRebuild = try c.decodeIfPresent(Bool.self, forKey: .forceRebuild) ?? false
        isRoundTrip = try c.decodeIfPresent(Bool.self, forKey: .isRoundTrip) ?? false
    }

    init(
        originCityId: Int64,
        categories: [String],
        tripDays: Int,
        maxDailyTravelHours: Int,
        transportModes: [String],
        season: String,
        travelStyle: String,
        forceRebuild: Bool = false,
        isRoundTrip: Bool = false
    ) {
        self.originCityId = originCityId
        self.categories = categories
        self.tripDays = tripDays
        self.maxDailyTravelHours = maxDailyTravelHours
        self.transportModes = transportModes
        self.season = season
        self.travelStyle = travelStyle
        self.forceRebuild = forceRebuild
        self.isRoundTrip = isRoundTrip
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(originCityId, forKey: .originCityId)
        try c.encode(categories, forKey: .categories)
        try c.encode(tripDays, forKey: .tripDays)
        try c.encode(maxDailyTravelHours, forKey: .maxDailyTravelHours)
        try c.encode(transportModes, forKey: .transportModes)
        try c.encode(season, forKey: .season)
        try c.encode(travelStyle, forKey: .travelStyle)
        try c.encode(forceRebuild, forKey: .forceRebuild)
        try c.encode(isRoundTrip, forKey: .isRoundTrip)
    }

    /// Нормализованные значения, готовые к передаче в `RoutePlanner.PlanInput`.
    func validateAndNormalize() throws -> NormalizedRouteRequest {
        guard tripDays >= 1, tripDays <= 30 else {
            throw APIError(.badRequest, code: "validation", message: "trip_days must be 1...30")
        }
        guard maxDailyTravelHours >= 1, maxDailyTravelHours <= 24 else {
            throw APIError(.badRequest, code: "validation", message: "max_daily_travel_hours must be 1...24")
        }
        let trimmedCats = categories
            .map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !trimmedCats.isEmpty else {
            throw APIError(.badRequest, code: "validation", message: "categories required")
        }
        guard !transportModes.isEmpty else {
            throw APIError(.badRequest, code: "validation", message: "transport_modes required")
        }
        var modes: Set<TransportMode> = []
        for raw in transportModes {
            let normalized = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard let mode = TransportMode(rawValue: normalized) else {
                throw APIError(.badRequest, code: "validation", message: "unsupported transport mode: \(raw)")
            }
            modes.insert(mode)
        }
        return NormalizedRouteRequest(
            originCityId: originCityId,
            categories: Array(Set(trimmedCats)).sorted(),
            tripDays: tripDays,
            maxDailyTravelHours: maxDailyTravelHours,
            transportModes: modes,
            season: RoutePlanner.Season.parse(season),
            travelStyle: RoutePlanner.TravelStyle.parse(travelStyle),
            isRoundTrip: isRoundTrip,
            forceRebuild: forceRebuild
        )
    }
}

/// Нормализованный запрос. Безопасный, готовый для домена.
struct NormalizedRouteRequest: Sendable {
    var originCityId: Int64
    var categories: [String]
    var tripDays: Int
    var maxDailyTravelHours: Int
    var transportModes: Set<TransportMode>
    var season: RoutePlanner.Season
    var travelStyle: RoutePlanner.TravelStyle
    var isRoundTrip: Bool
    var forceRebuild: Bool

    var requestHash: String {
        RequestHash.build(
            originCityId: originCityId,
            categories: categories,
            tripDays: tripDays,
            maxDailyTravelHours: maxDailyTravelHours,
            transportModes: transportModes.map(\.rawValue),
            season: season.rawValue,
            travelStyle: travelStyle.rawValue,
            isRoundTrip: isRoundTrip
        )
    }
}

// MARK: - Build response

struct RouteBuildResponse: Content {
    var routeId: UUID
    var status: String
    var totalScore: Double
    var coverage: Double
    var explanation: String
    var warnings: [RouteWarningDTO]
    var cities: [RouteCityBlock]
    var segments: [RouteSegmentDTO]
    var days: [DayPlanDTO]

    enum CodingKeys: String, CodingKey {
        case routeId = "route_id"
        case status
        case totalScore = "total_score"
        case coverage
        case explanation
        case warnings
        case cities
        case segments
        case days
    }
}

struct RouteWarningDTO: Content, Hashable {
    var code: String
    var message: String
}

struct RouteCityBlock: Content {
    var cityId: Int64
    var name: String
    var stayHours: Int
    var pois: [POIResponseDTO]

    enum CodingKeys: String, CodingKey {
        case cityId = "city_id"
        case name
        case stayHours = "stay_hours"
        case pois
    }
}

struct RouteSegmentDTO: Content {
    var fromCityId: Int64
    var toCityId: Int64
    var distanceKm: Double
    var travelTimeMin: Int
    var transportMode: String

    enum CodingKeys: String, CodingKey {
        case fromCityId = "from_city_id"
        case toCityId = "to_city_id"
        case distanceKm = "distance_km"
        case travelTimeMin = "travel_time_min"
        case transportMode = "transport_mode"
    }
}

struct DayPlanDTO: Content {
    var dayIndex: Int
    var cityId: Int64
    var pois: [POIResponseDTO]

    enum CodingKeys: String, CodingKey {
        case dayIndex = "day_index"
        case cityId = "city_id"
        case pois
    }
}

struct RouteListQuery: Content {
    var userId: UUID?
    var limit: Int?
    var offset: Int?
    var status: String?
    var saved: Bool?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case limit
        case offset
        case status
        case saved
    }
}

struct RouteListItem: Content {
    var routeId: UUID
    var requestId: UUID
    var totalScore: Double
    var totalDays: Int
    var status: String
    var isSaved: Bool

    enum CodingKeys: String, CodingKey {
        case routeId = "route_id"
        case requestId = "request_id"
        case totalScore = "total_score"
        case totalDays = "total_days"
        case status
        case isSaved = "is_saved"
    }
}

struct RouteRebuildRequest: Content {
    var originCityId: Int64?
    var categories: [String]?
    var tripDays: Int?
    var maxDailyTravelHours: Int?
    var transportModes: [String]?
    var season: String?
    var travelStyle: String?
    var isRoundTrip: Bool?

    enum CodingKeys: String, CodingKey {
        case originCityId = "origin_city_id"
        case categories
        case tripDays = "trip_days"
        case maxDailyTravelHours = "max_daily_travel_hours"
        case transportModes = "transport_modes"
        case season
        case travelStyle = "travel_style"
        case isRoundTrip = "is_round_trip"
    }

    init(
        originCityId: Int64? = nil,
        categories: [String]? = nil,
        tripDays: Int? = nil,
        maxDailyTravelHours: Int? = nil,
        transportModes: [String]? = nil,
        season: String? = nil,
        travelStyle: String? = nil,
        isRoundTrip: Bool? = nil
    ) {
        self.originCityId = originCityId
        self.categories = categories
        self.tripDays = tripDays
        self.maxDailyTravelHours = maxDailyTravelHours
        self.transportModes = transportModes
        self.season = season
        self.travelStyle = travelStyle
        self.isRoundTrip = isRoundTrip
    }
}
