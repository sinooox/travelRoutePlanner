import Vapor

struct RouteController: Sendable {
    private let service = RouteBuildService()

    func build(_ req: Request) async throws -> RouteBuildResponse {
        let user = try req.auth.require(User.self)
        let body = try req.content.decode(RouteBuildRequest.self)
        return try await service.build(body: body, user: user, on: req.db, logger: req.logger)
    }

    func getOne(_ req: Request) async throws -> RouteBuildResponse {
        let user = try req.auth.require(User.self)
        guard let id = req.parameters.get("routeId", as: UUID.self) else {
            throw APIError(.badRequest, code: "param", message: "routeId required")
        }
        return try await service.get(routeId: id, user: user, on: req.db)
    }

    func list(_ req: Request) async throws -> [RouteListItem] {
        let user = try req.auth.require(User.self)
        let q = try req.query.decode(RouteListQuery.self)
        return try await service.list(query: q, user: user, on: req.db)
    }

    func rebuild(_ req: Request) async throws -> RouteBuildResponse {
        let user = try req.auth.require(User.self)
        guard let id = req.parameters.get("routeId", as: UUID.self) else {
            throw APIError(.badRequest, code: "param", message: "routeId required")
        }
        let body: RouteRebuildRequest
        if (req.body.data?.readableBytes ?? 0) == 0 {
            body = RouteRebuildRequest()
        } else {
            body = try req.content.decode(RouteRebuildRequest.self)
        }
        return try await service.rebuild(routeId: id, body: body, user: user, on: req.db, logger: req.logger)
    }

    func save(_ req: Request) async throws -> HTTPStatus {
        let user = try req.auth.require(User.self)
        guard let id = req.parameters.get("routeId", as: UUID.self) else {
            throw APIError(.badRequest, code: "param", message: "routeId required")
        }
        try await service.setSaved(routeId: id, isSaved: true, user: user, on: req.db)
        return .ok
    }

    func unsave(_ req: Request) async throws -> HTTPStatus {
        let user = try req.auth.require(User.self)
        guard let id = req.parameters.get("routeId", as: UUID.self) else {
            throw APIError(.badRequest, code: "param", message: "routeId required")
        }
        try await service.setSaved(routeId: id, isSaved: false, user: user, on: req.db)
        return .ok
    }
}
