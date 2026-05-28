import Fluent
import FluentSQL

struct SeedMajorCityPOIs: AsyncMigration {
    func prepare(on database: any Database) async throws {
        guard let history = try await POICategory.query(on: database).filter(\.$code == "history").first(),
              let historyId = history.id
        else { return }

        let cities = try await City.query(on: database).filter(\.$country == "Russia").all()
        for city in cities {
            guard let cityId = city.id else { continue }
            let count = try await POI.query(on: database).filter(\.$city.$id == cityId).count()
            if count > 0 { continue }

            let poi = POI(
                cityID: cityId,
                name: "Главная площадь \(city.name)",
                description: "Рекомендуемая стартовая точка для знакомства с городом.",
                address: "Центр города, \(city.name)",
                imageURL: nil,
                lat: city.lat,
                lon: city.lon,
                weight: 1.0,
                popularity: 0.65,
                visitDurationMin: 90
            )
            try await poi.save(on: database)
            guard let poiId = poi.id else { continue }
            try await POICategoryLink(poiID: poiId, categoryID: historyId).save(on: database)
        }

        guard let sql = database as? any SQLDatabase else { return }
        try await sql.raw(
            """
            UPDATE pois
            SET address = COALESCE(address, 'Адрес уточняется')
            """
        ).run()
    }

    func revert(on database: any Database) async throws {}
}
