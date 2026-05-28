import Foundation

// MARK: - Auth

struct RegisterRequest: Encodable, Sendable {
    let email: String
    let password: String
    let fullName: String

    enum CodingKeys: String, CodingKey {
        case email
        case password
        case fullName = "full_name"
    }
}

struct LoginRequest: Encodable, Sendable {
    let email: String
    let password: String
}

struct RefreshRequest: Encodable, Sendable {
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

struct TokenResponse: Decodable, Sendable {
    let user: UserProfile
    let accessToken: String
    let refreshToken: String
    let tokenType: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case user
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
}

struct UserProfile: Codable, Sendable, Identifiable, Hashable {
    let id: UUID
    let email: String
    let fullName: String
    let role: String

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case fullName = "full_name"
        case role
    }
}

// MARK: - Catalog

struct PaginatedCities: Decodable, Sendable {
    let items: [CitySummary]
    let total: Int
}

struct CitySummary: Codable, Sendable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let country: String
    let region: String?
    let lat: Double
    let lon: Double
    let population: Int?
}

struct CityDetail: Decodable, Sendable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let country: String
    let region: String?
    let lat: Double
    let lon: Double
    let population: Int?
    let transportHubScore: Double
    let avgStayHours: Int
    let poiCount: Int
    let categories: [CategoryCount]
}

struct CategoryCount: Codable, Sendable, Hashable {
    let code: String
    let name: String
    let count: Int
}

struct PaginatedPOIs: Decodable, Sendable {
    let items: [POI]
    let total: Int
}

struct POI: Decodable, Sendable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let description: String?
    let address: String?
    let imageURL: String?
    let lat: Double
    let lon: Double
    let weight: Double
    let popularity: Double
    let visitDurationMin: Int
    let categories: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case address
        case imageURL = "image_url"
        case imageURLCamel = "imageURL"
        case lat
        case lon
        case weight
        case popularity
        case visitDurationMin = "visit_duration_min"
        case visitDurationMinCamel = "visitDurationMin"
        case categories
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        address = try c.decodeIfPresent(String.self, forKey: .address)
        imageURL = try c.decodeEitherIfPresent(String.self, primary: .imageURL, fallback: .imageURLCamel)
        lat = try c.decode(Double.self, forKey: .lat)
        lon = try c.decode(Double.self, forKey: .lon)
        weight = try c.decode(Double.self, forKey: .weight)
        popularity = try c.decode(Double.self, forKey: .popularity)
        visitDurationMin = try c.decodeEither(Int.self, primary: .visitDurationMin, fallback: .visitDurationMinCamel)
        categories = try c.decode([String].self, forKey: .categories)
    }
}

enum CategoryLocalizer {
    static func title(for code: String) -> String {
        switch code {
        case "history": return "История"
        case "architecture": return "Архитектура"
        case "science": return "Наука"
        case "nature": return "Природа"
        case "art": return "Искусство"
        case "food": return "Еда"
        case "family": return "Семья"
        default: return code
        }
    }
}

// MARK: - Transport modes (mirror backend `TransportMode`)

enum TransportModeOption: String, CaseIterable, Identifiable, Hashable {
    case car
    case train
    case bus
    case plane
    case ferry
    case bike
    case walk
    case metro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .car: return "Автомобиль"
        case .train: return "Поезд"
        case .bus: return "Автобус"
        case .plane: return "Самолёт"
        case .ferry: return "Паром"
        case .bike: return "Велосипед"
        case .walk: return "Пешком"
        case .metro: return "Метро"
        }
    }

    var systemImage: String {
        switch self {
        case .car: return "car"
        case .train: return "tram"
        case .bus: return "bus"
        case .plane: return "airplane"
        case .ferry: return "ferry"
        case .bike: return "bicycle"
        case .walk: return "figure.walk"
        case .metro: return "tram.tunnel.fill"
        }
    }
}

enum TravelStyleOption: String, CaseIterable, Identifiable, Hashable {
    case relaxed, balanced, intense
    var id: String { rawValue }
    var title: String {
        switch self {
        case .relaxed: return "Размеренный"
        case .balanced: return "Сбалансированный"
        case .intense: return "Насыщенный"
        }
    }
}

enum SeasonOption: String, CaseIterable, Identifiable, Hashable {
    case spring, summer, autumn, winter
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spring: return "Весна"
        case .summer: return "Лето"
        case .autumn: return "Осень"
        case .winter: return "Зима"
        }
    }

    /// Сезон по текущей дате (Северное полушарие).
    static func current(at date: Date = Date()) -> SeasonOption {
        let month = Calendar(identifier: .gregorian).component(.month, from: date)
        switch month {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }
}

// MARK: - Routes

struct RouteBuildRequest: Encodable, Sendable {
    let originCityId: Int64
    let categories: [String]
    let tripDays: Int
    let maxDailyTravelHours: Int
    let transportModes: [String]
    let season: String
    let travelStyle: String
    let isRoundTrip: Bool
    let forceRebuild: Bool

    init(
        originCityId: Int64,
        categories: [String],
        tripDays: Int,
        maxDailyTravelHours: Int,
        transportModes: [String],
        season: String,
        travelStyle: String,
        isRoundTrip: Bool = false,
        forceRebuild: Bool = false
    ) {
        self.originCityId = originCityId
        self.categories = categories
        self.tripDays = tripDays
        self.maxDailyTravelHours = maxDailyTravelHours
        self.transportModes = transportModes
        self.season = season
        self.travelStyle = travelStyle
        self.isRoundTrip = isRoundTrip
        self.forceRebuild = forceRebuild
    }

    enum CodingKeys: String, CodingKey {
        case originCityId = "origin_city_id"
        case categories
        case tripDays = "trip_days"
        case maxDailyTravelHours = "max_daily_travel_hours"
        case transportModes = "transport_modes"
        case season
        case travelStyle = "travel_style"
        case isRoundTrip = "is_round_trip"
        case forceRebuild = "force_rebuild"
    }
}

struct RouteRebuildBody: Encodable, Sendable {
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

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try originCityId.map { try c.encode($0, forKey: .originCityId) }
        try categories.map { try c.encode($0, forKey: .categories) }
        try tripDays.map { try c.encode($0, forKey: .tripDays) }
        try maxDailyTravelHours.map { try c.encode($0, forKey: .maxDailyTravelHours) }
        try transportModes.map { try c.encode($0, forKey: .transportModes) }
        try season.map { try c.encode($0, forKey: .season) }
        try travelStyle.map { try c.encode($0, forKey: .travelStyle) }
        try isRoundTrip.map { try c.encode($0, forKey: .isRoundTrip) }
    }

    var isEmpty: Bool {
        originCityId == nil && categories == nil && tripDays == nil && maxDailyTravelHours == nil
            && transportModes == nil && season == nil && travelStyle == nil && isRoundTrip == nil
    }
}

struct RouteBuildResponse: Decodable, Sendable {
    let routeId: UUID
    let status: String
    let totalScore: Double
    let coverage: Double
    let explanation: String
    let warnings: [RouteWarning]
    let cities: [RouteCityBlock]
    let segments: [RouteSegment]
    let days: [DayPlan]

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

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.routeId = try c.decode(UUID.self, forKey: .routeId)
        self.status = try c.decode(String.self, forKey: .status)
        self.totalScore = try c.decode(Double.self, forKey: .totalScore)
        self.coverage = try c.decodeIfPresent(Double.self, forKey: .coverage) ?? 0
        self.explanation = try c.decodeIfPresent(String.self, forKey: .explanation) ?? ""
        self.warnings = try c.decodeIfPresent([RouteWarning].self, forKey: .warnings) ?? []
        self.cities = try c.decode([RouteCityBlock].self, forKey: .cities)
        self.segments = try c.decode([RouteSegment].self, forKey: .segments)
        self.days = try c.decode([DayPlan].self, forKey: .days)
    }
}

struct RouteWarning: Decodable, Sendable, Hashable, Identifiable {
    let code: String
    let message: String
    var id: String { code }
}

struct RouteCityBlock: Decodable, Sendable, Identifiable, Hashable {
    let cityId: Int64
    let name: String
    let stayHours: Int
    let pois: [POI]

    var id: Int64 { cityId }

    enum CodingKeys: String, CodingKey {
        case cityId = "city_id"
        case name
        case stayHours = "stay_hours"
        case pois
    }
}

struct RouteSegment: Decodable, Sendable, Identifiable, Hashable {
    let fromCityId: Int64
    let toCityId: Int64
    let distanceKm: Double
    let travelTimeMin: Int
    let transportMode: String

    var id: String { "\(fromCityId)-\(toCityId)-\(transportMode)" }

    enum CodingKeys: String, CodingKey {
        case fromCityId = "from_city_id"
        case toCityId = "to_city_id"
        case distanceKm = "distance_km"
        case travelTimeMin = "travel_time_min"
        case transportMode = "transport_mode"
    }
}

struct DayPlan: Decodable, Sendable, Identifiable, Hashable {
    let dayIndex: Int
    let cityId: Int64
    let pois: [POI]

    var id: String { "\(dayIndex)-\(cityId)" }

    enum CodingKeys: String, CodingKey {
        case dayIndex = "day_index"
        case cityId = "city_id"
        case pois
    }
}

struct RouteListItem: Decodable, Sendable, Identifiable, Hashable {
    let routeId: UUID
    let requestId: UUID
    let totalScore: Double
    let totalDays: Int
    let status: String
    let isSaved: Bool

    var id: UUID { routeId }

    enum CodingKeys: String, CodingKey {
        case routeId = "route_id"
        case requestId = "request_id"
        case totalScore = "total_score"
        case totalDays = "total_days"
        case status
        case isSaved = "is_saved"
    }
}

// MARK: - Admin

struct AdminCreateCityRequest: Encodable, Sendable {
    let name: String
    let country: String
    let region: String?
    let lat: Double
    let lon: Double
    let population: Int?
    let transportHubScore: Double
    let avgStayHours: Int

    enum CodingKeys: String, CodingKey {
        case name, country, region, lat, lon, population
        case transportHubScore = "transport_hub_score"
        case avgStayHours = "avg_stay_hours"
    }
}

struct AdminCreatePOIRequest: Encodable, Sendable {
    let cityId: Int64
    let name: String
    let description: String?
    let address: String?
    let imageURL: String?
    let lat: Double
    let lon: Double
    let weight: Double
    let popularity: Double
    let visitDurationMin: Int
    let categories: [String]

    enum CodingKeys: String, CodingKey {
        case cityId = "city_id"
        case name
        case description
        case address
        case imageURL = "image_url"
        case lat, lon, weight, popularity, categories
        case visitDurationMin = "visit_duration_min"
    }
}

struct AdminUpdatePOIRequest: Encodable, Sendable {
    let name: String?
    let description: String?
    let address: String?
    let imageURL: String?
    let categories: [String]?

    enum CodingKeys: String, CodingKey {
        case name
        case description
        case address
        case imageURL = "image_url"
        case categories
    }
}

struct AdminUpdateUserRoleRequest: Encodable, Sendable {
    let role: String
}
