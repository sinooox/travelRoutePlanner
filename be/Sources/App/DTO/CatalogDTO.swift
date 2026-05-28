import Vapor

struct CityListQuery: Content {
    var q: String?
    var country: String?
    var region: String?
    var limit: Int?
    var offset: Int?
}

struct PaginatedCities: Content {
    var items: [CitySummaryDTO]
    var total: Int
}

struct CitySummaryDTO: Content {
    var id: Int64
    var name: String
    var country: String
    var region: String?
    var lat: Double
    var lon: Double
    var population: Int?
}

struct CityDetailDTO: Content {
    var id: Int64
    var name: String
    var country: String
    var region: String?
    var lat: Double
    var lon: Double
    var population: Int?
    var transportHubScore: Double
    var avgStayHours: Int
    var poiCount: Int
    var categories: [CategoryCountDTO]
}

struct CategoryCountDTO: Content {
    var code: String
    var name: String
    var count: Int
}

struct POIListQuery: Content {
    var category: String?
    var limit: Int?
    var offset: Int?
}

struct PaginatedPOIs: Content {
    var items: [POIResponseDTO]
    var total: Int
}

struct POIResponseDTO: Content {
    var id: Int64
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
        case id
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
