import Fluent
import Vapor

final class RefreshToken: Model, @unchecked Sendable {
    static let schema = "refresh_tokens"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "user_id")
    var user: User

    @Field(key: "token_hash")
    var tokenHash: String

    @OptionalField(key: "user_agent")
    var userAgent: String?

    @OptionalField(key: "ip_address")
    var ipAddress: String?

    @Field(key: "expires_at")
    var expiresAt: Date

    @OptionalField(key: "revoked_at")
    var revokedAt: Date?

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    init() {}

    init(
        id: UUID? = nil,
        userID: User.IDValue,
        tokenHash: String,
        userAgent: String? = nil,
        ipAddress: String? = nil,
        expiresAt: Date,
        revokedAt: Date? = nil
    ) {
        self.id = id
        self.$user.id = userID
        self.tokenHash = tokenHash
        self.userAgent = userAgent
        self.ipAddress = ipAddress
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
    }
}
