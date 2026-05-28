import Fluent
import Vapor

struct CatalogService: Sendable {
    func listCities(on db: any Database, query: CityListQuery) async throws -> PaginatedCities {
        let limit = min(max(query.limit ?? 20, 1), 200)
        let offset = max(query.offset ?? 0, 0)
        var q = City.query(on: db)
        if let c = query.country, !c.isEmpty {
            q = q.filter(\.$country == c)
        }
        if let r = query.region, !r.isEmpty {
            q = q.filter(\.$region == r)
        }
        if let search = query.q, !search.isEmpty {
            q = q.filter(\.$name, .contains(inverse: false, .anywhere), search)
        }
        let total = try await q.count()
        let rows = try await q.range(offset..<(offset + limit)).sort(\.$name).all()
        let items = rows.compactMap { c -> CitySummaryDTO? in
            guard let id = c.id else { return nil }
            return CitySummaryDTO(
                id: id,
                name: c.name,
                country: c.country,
                region: c.region,
                lat: c.lat,
                lon: c.lon,
                population: c.population
            )
        }
        return PaginatedCities(items: items, total: total)
    }

    func cityDetail(id: Int64, on db: any Database) async throws -> CityDetailDTO {
        guard let city = try await City.find(id, on: db) else {
            throw APIError(.notFound, code: "city", message: "City not found")
        }
        let pois = try await POI.query(on: db).filter(\.$city.$id == id).with(\.$categories).all()
        var catMap: [String: (name: String, count: Int)] = [:]
        for p in pois {
            for c in p.categories {
                let code = c.code
                let cur = catMap[code] ?? (c.name, 0)
                catMap[code] = (cur.name, cur.1 + 1)
            }
        }
        let categories = catMap.map { k, v in CategoryCountDTO(code: k, name: v.name, count: v.1) }
            .sorted { $0.code < $1.code }
        return CityDetailDTO(
            id: id,
            name: city.name,
            country: city.country,
            region: city.region,
            lat: city.lat,
            lon: city.lon,
            population: city.population,
            transportHubScore: city.transportHubScore,
            avgStayHours: city.avgStayHours,
            poiCount: pois.count,
            categories: categories
        )
    }

    func listPOIs(cityId: Int64, on db: any Database, query: POIListQuery) async throws -> PaginatedPOIs {
        guard try await City.find(cityId, on: db) != nil else {
            throw APIError(.notFound, code: "city", message: "City not found")
        }
        let limit = min(max(query.limit ?? 50, 1), 200)
        let offset = max(query.offset ?? 0, 0)
        let all = try await POI.query(on: db).filter(\.$city.$id == cityId).with(\.$categories).sort(\.$name).all()
        let filtered: [POI]
        if let cat = query.category, !cat.isEmpty {
            filtered = all.filter { p in p.categories.contains { $0.code == cat } }
        } else {
            filtered = all
        }
        let total = filtered.count
        let slice = Array(filtered.dropFirst(offset).prefix(limit))
        let items = try slice.map { try poiDTO(from: $0) }
        return PaginatedPOIs(items: items, total: total)
    }

    private func poiDTO(from p: POI) throws -> POIResponseDTO {
        guard let id = p.id else {
            throw APIError(.internalServerError, code: "poi", message: "POI id missing")
        }
        let codes = p.categories.map(\.code)
        return POIResponseDTO(
            id: id,
            name: p.name,
            description: p.description,
            address: p.address,
            imageURL: p.imageURL,
            lat: p.lat,
            lon: p.lon,
            weight: p.weight,
            popularity: p.popularity,
            visitDurationMin: p.visitDurationMin,
            categories: codes
        )
    }
}
