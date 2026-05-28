import Foundation
import JWT
import JWTKit

struct AccessTokenPayload: JWTPayload {
    var subject: SubjectClaim
    var exp: ExpirationClaim
    /// Уникальный id токена (RFC 7519 `jti`) для отзыва при logout.
    var jti: String

    func verify(using _: JWTSigner) throws {
        try exp.verifyNotExpired()
    }
}
