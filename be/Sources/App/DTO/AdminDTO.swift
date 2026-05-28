import Vapor

struct AdminCreateCityRequest: Content {
    var name: String
    var country: String
    var region: String?
    var lat: Double
    var lon: Double
    var population: Int?
    var transportHubScore: Double
    var avgStayHours: Int
}

struct AdminCreatePOIRequest: Content {
    var cityId: Int64
    var name: String
    var description: String?
    var address: String?
    var imageURL: String?
    var lat: Double
    var lon: Double
    var weight: Double
    var popularity: Double
    var visitDurationMin: Int
    var categories: [String]

    enum CodingKeys: String, CodingKey {
        case cityId = "city_id"
        case name
        case description
        case address
        case imageURL = "image_url"
        case lat
        case lon
        case weight
        case popularity
        case visitDurationMin = "visit_duration_min"
        case categories
    }
}

struct AdminUpdatePOIRequest: Content {
    var name: String?
    var description: String?
    var address: String?
    var imageURL: String?
    var lat: Double?
    var lon: Double?
    var weight: Double?
    var popularity: Double?
    var visitDurationMin: Int?
    var categories: [String]?

    enum CodingKeys: String, CodingKey {
        case name
        case description
        case address
        case imageURL = "image_url"
        case lat
        case lon
        case weight
        case popularity
        case visitDurationMin = "visit_duration_min"
        case categories
    }
}

struct AdminUpdateUserRoleRequest: Content {
    var role: String
}
