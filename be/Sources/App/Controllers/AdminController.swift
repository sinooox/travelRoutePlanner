import Fluent
import Vapor

struct AdminController: Sendable {
    func users(_ req: Request) async throws -> [UserDTO] {
        try requireAdmin(req)
        let rows = try await User.query(on: req.db).sort(\.$createdAt, .descending).all()
        return try rows.map(UserDTO.init(from:))
    }

    func updateUserRole(_ req: Request) async throws -> UserDTO {
        try requireAdmin(req)
        guard let userID = req.parameters.get("userId", as: UUID.self) else {
            throw APIError(.badRequest, code: "param", message: "userId required")
        }
        let body = try req.content.decode(AdminUpdateUserRoleRequest.self)
        let role = body.role.lowercased()
        guard ["user", "admin"].contains(role) else {
            throw APIError(.badRequest, code: "validation", message: "role must be user or admin")
        }
        guard let user = try await User.find(userID, on: req.db) else {
            throw APIError(.notFound, code: "user", message: "User not found")
        }
        user.role = role
        try await user.save(on: req.db)
        return try UserDTO(from: user)
    }

    func createCity(_ req: Request) async throws -> CitySummaryDTO {
        try requireAdmin(req)
        let body = try req.content.decode(AdminCreateCityRequest.self)
        let city = City(
            name: body.name,
            country: body.country,
            region: body.region,
            lat: body.lat,
            lon: body.lon,
            population: body.population,
            transportHubScore: body.transportHubScore,
            avgStayHours: body.avgStayHours
        )
        try await city.save(on: req.db)
        guard let id = city.id else {
            throw APIError(.internalServerError, code: "city", message: "City id missing")
        }
        return CitySummaryDTO(
            id: id,
            name: city.name,
            country: city.country,
            region: city.region,
            lat: city.lat,
            lon: city.lon,
            population: city.population
        )
    }

    func createPOI(_ req: Request) async throws -> POIResponseDTO {
        try requireAdmin(req)
        let body = try req.content.decode(AdminCreatePOIRequest.self)
        guard try await City.find(body.cityId, on: req.db) != nil else {
            throw APIError(.notFound, code: "city", message: "City not found")
        }
        let poi = POI(
            cityID: body.cityId,
            name: body.name,
            description: body.description,
            address: body.address,
            imageURL: body.imageURL,
            lat: body.lat,
            lon: body.lon,
            weight: body.weight,
            popularity: body.popularity,
            visitDurationMin: body.visitDurationMin
        )
        try await poi.save(on: req.db)
        guard let poiId = poi.id else {
            throw APIError(.internalServerError, code: "poi", message: "POI id missing")
        }
        try await replaceCategories(for: poiId, codes: body.categories, on: req.db)
        return try await loadPOI(poiId: poiId, on: req.db)
    }

    func updatePOI(_ req: Request) async throws -> POIResponseDTO {
        try requireAdmin(req)
        guard let poiId = req.parameters.get("poiId", as: Int64.self) else {
            throw APIError(.badRequest, code: "param", message: "poiId required")
        }
        guard let poi = try await POI.find(poiId, on: req.db) else {
            throw APIError(.notFound, code: "poi", message: "POI not found")
        }
        let body = try req.content.decode(AdminUpdatePOIRequest.self)
        poi.name = body.name ?? poi.name
        poi.description = body.description ?? poi.description
        poi.address = body.address ?? poi.address
        poi.imageURL = body.imageURL ?? poi.imageURL
        poi.lat = body.lat ?? poi.lat
        poi.lon = body.lon ?? poi.lon
        poi.weight = body.weight ?? poi.weight
        poi.popularity = body.popularity ?? poi.popularity
        poi.visitDurationMin = body.visitDurationMin ?? poi.visitDurationMin
        try await poi.save(on: req.db)
        if let categories = body.categories {
            try await replaceCategories(for: poiId, codes: categories, on: req.db)
        }
        return try await loadPOI(poiId: poiId, on: req.db)
    }

    private func requireAdmin(_ req: Request) throws {
        let user = try req.auth.require(User.self)
        guard user.role.lowercased() == "admin" else {
            throw APIError(.forbidden, code: "forbidden", message: "Admin role required")
        }
    }

    private func replaceCategories(for poiId: Int64, codes: [String], on db: any Database) async throws {
        try await POICategoryLink.query(on: db).filter(\.$id.$poi.$id == poiId).delete()
        if codes.isEmpty { return }
        let categories = try await POICategory.query(on: db).filter(\.$code ~~ codes).all()
        for category in categories {
            guard let catId = category.id else { continue }
            try await POICategoryLink(poiID: poiId, categoryID: catId).save(on: db)
        }
    }

    private func loadPOI(poiId: Int64, on db: any Database) async throws -> POIResponseDTO {
        guard let poi = try await POI.query(on: db).filter(\.$id == poiId).with(\.$categories).first() else {
            throw APIError(.notFound, code: "poi", message: "POI not found")
        }
        let categories = poi.categories.map(\.code)
        return POIResponseDTO(
            id: poiId,
            name: poi.name,
            description: poi.description,
            address: poi.address,
            imageURL: poi.imageURL,
            lat: poi.lat,
            lon: poi.lon,
            weight: poi.weight,
            popularity: poi.popularity,
            visitDurationMin: poi.visitDurationMin,
            categories: categories
        )
    }
}
