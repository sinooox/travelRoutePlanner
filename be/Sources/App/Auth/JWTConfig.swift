import Foundation
import Vapor

enum JWTSecrets {
    static func signingKey(from environment: Environment) throws -> String {
        guard let secret = Environment.get("JWT_SECRET"), secret.count >= 32 else {
            throw APIError(
                .internalServerError,
                code: "config",
                message: "JWT_SECRET must be set and at least 32 characters (configure .env)"
            )
        }
        return secret
    }

    static let accessTokenLifetime: TimeInterval = 15 * 60
    static let refreshTokenLifetime: TimeInterval = 30 * 24 * 60 * 60
}
