import Vapor

struct CityController: Sendable {
    private let catalog = CatalogService()

    func list(_ req: Request) async throws -> PaginatedCities {
        let q = try req.query.decode(CityListQuery.self)
        return try await catalog.listCities(on: req.db, query: q)
    }

    func detail(_ req: Request) async throws -> CityDetailDTO {
        guard let id = req.parameters.get("cityId", as: Int64.self) else {
            throw APIError(.badRequest, code: "param", message: "cityId required")
        }
        return try await catalog.cityDetail(id: id, on: req.db)
    }

    func pois(_ req: Request) async throws -> PaginatedPOIs {
        guard let id = req.parameters.get("cityId", as: Int64.self) else {
            throw APIError(.badRequest, code: "param", message: "cityId required")
        }
        let q = try req.query.decode(POIListQuery.self)
        return try await catalog.listPOIs(cityId: id, on: req.db, query: q)
    }
}
