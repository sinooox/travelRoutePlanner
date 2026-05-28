import Vapor

struct AuthController: Sendable {
    private let service = AuthService()

    func register(_ req: Request) async throws -> TokenResponse {
        let body = try req.content.decode(RegisterRequest.self)
        return try await service.register(body, on: req.db, request: req)
    }

    func login(_ req: Request) async throws -> TokenResponse {
        let body = try req.content.decode(LoginRequest.self)
        return try await service.login(body, on: req.db, request: req)
    }

    func refresh(_ req: Request) async throws -> TokenResponse {
        try await service.refresh(on: req.db, request: req)
    }

    func logout(_ req: Request) async throws -> HTTPStatus {
        try await service.logout(on: req.db, request: req)
        return .noContent
    }

    func me(_ req: Request) async throws -> UserDTO {
        let user = try req.auth.require(User.self)
        return try UserDTO(from: user)
    }
}
