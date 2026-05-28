import Fluent
import Vapor

struct HealthController: Sendable {
    func healthz(_ req: Request) async throws -> HTTPStatus {
        .ok
    }

    func readyz(_ req: Request) async throws -> HTTPStatus {
        _ = try await City.query(on: req.db).limit(1).all()
        return .ok
    }
}
