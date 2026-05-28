import Fluent
import Vapor

struct UserBearerAuthenticator: AsyncBearerAuthenticator {
    typealias User = App.User

    func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
        let payload = try request.jwt.verify(bearer.token, as: AccessTokenPayload.self)
        guard let jti = UUID(uuidString: payload.jti) else {
            throw Abort(.unauthorized)
        }
        if try await RevokedAccessToken.find(jti, on: request.db) != nil {
            throw Abort(.unauthorized)
        }
        guard let id = UUID(uuidString: payload.subject.value) else {
            throw Abort(.unauthorized)
        }
        guard let user = try await User.query(on: request.db)
            .filter(\.$id == id)
            .filter(\.$isActive == true)
            .first()
        else {
            throw Abort(.unauthorized)
        }
        request.auth.login(user)
    }
}
