import Fluent
import Vapor

struct SeedDemoData: AsyncMigration {
    func prepare(on database: any Database) async throws {
        guard try await POICategory.query(on: database).count() == 0 else {
            return
        }

        let cats: [(String, String)] = [
            ("history", "History"),
            ("architecture", "Architecture"),
            ("science", "Science"),
            ("nature", "Nature"),
            ("art", "Art"),
            ("food", "Food"),
            ("family", "Family"),
        ]
        var catModels: [String: POICategory] = [:]
        for (code, name) in cats {
            let c = POICategory(code: code, name: name)
            try await c.save(on: database)
            catModels[code] = c
        }

        let cityData: [(String, String, String?, Double, Double, Int, Double, Int)] = [
            ("Moscow", "Russia", "Central", 55.7558, 37.6173, 12_500_000, 95, 8),
            ("Tver", "Russia", "Tver Oblast", 56.8587, 35.9176, 420_000, 62, 7),
            ("Veliky Novgorod", "Russia", "Novgorod Oblast", 58.5213, 31.2755, 220_000, 58, 8),
            ("Saint Petersburg", "Russia", "Northwestern", 59.9343, 30.3351, 5_400_000, 98, 10),
            ("Pskov", "Russia", "Pskov Oblast", 57.8193, 28.3328, 200_000, 52, 6),
            ("Vyborg", "Russia", "Leningrad Oblast", 60.7136, 28.7528, 80_000, 64, 7),
        ]

        var cities: [City] = []
        for row in cityData {
            let city = City(
                name: row.0,
                country: row.1,
                region: row.2,
                lat: row.3,
                lon: row.4,
                population: row.5,
                transportHubScore: row.6,
                avgStayHours: row.7
            )
            try await city.save(on: database)
            cities.append(city)
        }

        func cityId(_ name: String) throws -> Int64 {
            guard let c = cities.first(where: { $0.name == name }), let id = c.id else {
                throw Abort(.internalServerError)
            }
            return id
        }

        let edges: [(String, String, Double, Int, [String])] = [
            ("Moscow", "Tver", 180, 150, ["train", "car"]),
            ("Tver", "Veliky Novgorod", 260, 200, ["car", "bus"]),
            ("Veliky Novgorod", "Saint Petersburg", 190, 160, ["train", "car"]),
            ("Saint Petersburg", "Vyborg", 140, 110, ["train", "car"]),
            ("Veliky Novgorod", "Pskov", 250, 210, ["car"]),
            ("Saint Petersburg", "Pskov", 280, 230, ["car", "bus"]),
        ]
        for e in edges {
            let edge = CityEdge(
                fromCityID: try cityId(e.0),
                toCityID: try cityId(e.1),
                distanceKm: e.2,
                travelTimeMin: e.3,
                transportModes: e.4,
                basePenalty: 0.5
            )
            try await edge.save(on: database)
        }

        func addPoi(
            cityName: String,
            name: String,
            lat: Double,
            lon: Double,
            weight: Double,
            popularity: Double,
            categories: [String]
        ) async throws {
            let cid = try cityId(cityName)
            let poi = POI(
                cityID: cid,
                name: name,
                description: nil,
                lat: lat,
                lon: lon,
                weight: weight,
                popularity: popularity,
                visitDurationMin: 90
            )
            try await poi.save(on: database)
            guard let pid = poi.id else { return }
            for code in categories {
                guard let cat = catModels[code] else { continue }
                guard let catId = cat.id else { continue }
                try await POICategoryLink(poiID: pid, categoryID: catId).save(on: database)
            }
        }

        try await addPoi(cityName: "Moscow", name: "Red Square", lat: 55.7539, lon: 37.6208, weight: 1.2, popularity: 1.0, categories: ["history", "architecture"])
        try await addPoi(cityName: "Moscow", name: "Tretyakov Gallery", lat: 55.7415, lon: 37.6208, weight: 1.1, popularity: 0.9, categories: ["art", "history"])
        try await addPoi(cityName: "Tver", name: "Travel Palace", lat: 56.8580, lon: 35.9110, weight: 0.9, popularity: 0.5, categories: ["architecture", "history"])
        try await addPoi(cityName: "Veliky Novgorod", name: "Kremlin of Novgorod", lat: 58.5210, lon: 31.2750, weight: 1.3, popularity: 0.8, categories: ["history", "architecture"])
        try await addPoi(cityName: "Saint Petersburg", name: "Hermitage Museum", lat: 59.9398, lon: 30.3146, weight: 1.4, popularity: 1.0, categories: ["art", "history"])
        try await addPoi(cityName: "Saint Petersburg", name: "Peterhof Palace", lat: 59.8854, lon: 29.9090, weight: 1.2, popularity: 0.95, categories: ["architecture", "history"])
        try await addPoi(cityName: "Pskov", name: "Pskov Krom", lat: 57.8190, lon: 28.3320, weight: 1.0, popularity: 0.6, categories: ["history"])
        try await addPoi(cityName: "Vyborg", name: "Vyborg Castle", lat: 60.7130, lon: 28.7520, weight: 0.95, popularity: 0.55, categories: ["history", "architecture"])
    }

    func revert(on database: any Database) async throws {}
}
