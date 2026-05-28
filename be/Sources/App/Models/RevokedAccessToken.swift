import Fluent
import Vapor

/// Отозванные access JWT (по `jti`) после logout; запись можно чистить по `expires_at` фоновой задачей.
final class RevokedAccessToken: Model, @unchecked Sendable {
    static let schema = "revoked_access_tokens"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "expires_at")
    var expiresAt: Date

    init() {}

    init(id: UUID, expiresAt: Date) {
        self.id = id
        self.expiresAt = expiresAt
    }
}
