import BCrypt
import Fluent
import Foundation
import JWT
import JWTKit
import Vapor

struct AuthService: Sendable {
    func register(_ body: RegisterRequest, on db: any Database, request: Request) async throws -> TokenResponse {
        try body.validate()
        let existing = try await User.query(on: db).filter(\.$email == body.email.lowercased()).first()
        if existing != nil {
            throw APIError(.conflict, code: "email_taken", message: "Email already registered")
        }
        let hasAdmin = try await User.query(on: db).filter(\.$role == "admin").count() > 0
        let hash = try Hash.make(message: body.password).makeString()
        let user = User(
            email: body.email.lowercased(),
            passwordHash: hash,
            fullName: body.fullName,
            role: hasAdmin ? "user" : "admin",
            isActive: true
        )
        try await user.save(on: db)
        return try await issueTokens(for: user, on: db, request: request)
    }

    func login(_ body: LoginRequest, on db: any Database, request: Request) async throws -> TokenResponse {
        guard let user = try await User.query(on: db).filter(\.$email == body.email.lowercased()).first() else {
            throw APIError(.unauthorized, code: "invalid_credentials", message: "Invalid email or password")
        }
        guard try Hash.verify(message: body.password, matches: user.passwordHash) else {
            throw APIError(.unauthorized, code: "invalid_credentials", message: "Invalid email or password")
        }
        guard user.isActive else {
            throw APIError(.forbidden, code: "inactive", message: "Account disabled")
        }
        return try await issueTokens(for: user, on: db, request: request)
    }

    func refresh(on db: any Database, request: Request) async throws -> TokenResponse {
        let token: String?
        if let body = try? request.content.decode(RefreshRequest.self), let t = body.refreshToken, !t.isEmpty {
            token = t
        } else if let c = request.cookies["refresh_token"]?.string, !c.isEmpty {
            token = c
        } else {
            token = nil
        }
        guard let raw = token else {
            throw APIError(.unauthorized, code: "refresh_missing", message: "Refresh token missing")
        }
        let hash = TokenHasher.sha256Hex(raw)
        guard let record = try await RefreshToken.query(on: db)
            .filter(\.$tokenHash == hash)
            .filter(\.$revokedAt == nil)
            .first(),
            record.expiresAt > Date()
        else {
            throw APIError(.unauthorized, code: "refresh_invalid", message: "Refresh token invalid or revoked")
        }
        record.revokedAt = Date()
        try await record.update(on: db)
        guard let user = try await User.find(record.$user.id, on: db) else {
            throw APIError(.unauthorized, code: "user_missing", message: "User not found")
        }
        return try await issueTokens(for: user, on: db, request: request)
    }

    func logout(on db: any Database, request: Request) async throws {
        if let bearer = request.headers.bearerAuthorization {
            try await revokeAccessTokenIfValid(bearer.token, on: db, request: request)
        }
        let refreshRaw: String?
        if let body = try? request.content.decode(RefreshRequest.self), let t = body.refreshToken, !t.isEmpty {
            refreshRaw = t
        } else if let c = request.cookies["refresh_token"]?.string, !c.isEmpty {
            refreshRaw = c
        } else {
            refreshRaw = nil
        }
        if refreshRaw == nil, request.headers.bearerAuthorization == nil {
            throw APIError(.badRequest, code: "token_missing", message: "Send refresh_token and/or Authorization: Bearer access token")
        }
        guard let raw = refreshRaw else { return }
        let hash = TokenHasher.sha256Hex(raw)
        guard let record = try await RefreshToken.query(on: db).filter(\.$tokenHash == hash).first() else {
            return
        }
        record.revokedAt = Date()
        try await record.update(on: db)
    }

    /// Добавляет `jti` в таблицу отзыва (идемпотентно). Невалидный/просроченный JWT игнорируется.
    private func revokeAccessTokenIfValid(_ rawAccess: String, on db: any Database, request: Request) async throws {
        let payload: AccessTokenPayload
        do {
            payload = try request.jwt.verify(rawAccess, as: AccessTokenPayload.self)
        } catch {
            return
        }
        guard let jti = UUID(uuidString: payload.jti) else { return }
        if try await RevokedAccessToken.find(jti, on: db) != nil { return }
        let row = RevokedAccessToken(id: jti, expiresAt: payload.exp.value)
        try await row.save(on: db)
    }

    private func issueTokens(for user: User, on db: any Database, request: Request) async throws -> TokenResponse {
        guard let userId = user.id else {
            throw APIError(.internalServerError, code: "user", message: "Missing id")
        }
        let exp = Date().addingTimeInterval(JWTSecrets.accessTokenLifetime)
        let jti = UUID().uuidString
        let payload = AccessTokenPayload(
            subject: SubjectClaim(value: userId.uuidString),
            exp: ExpirationClaim(value: exp),
            jti: jti
        )
        let access = try request.jwt.sign(payload)
        let refreshRaw = randomURLSafeString(byteCount: 48)
        let refreshHash = TokenHasher.sha256Hex(refreshRaw)
        let refresh = RefreshToken(
            userID: userId,
            tokenHash: refreshHash,
            userAgent: request.headers.first(name: .userAgent),
            ipAddress: request.remoteAddress?.ipAddress,
            expiresAt: Date().addingTimeInterval(JWTSecrets.refreshTokenLifetime)
        )
        try await refresh.save(on: db)
        return TokenResponse(
            user: try UserDTO(from: user),
            accessToken: access,
            refreshToken: refreshRaw,
            tokenType: "bearer",
            expiresIn: Int(JWTSecrets.accessTokenLifetime)
        )
    }

    private func randomURLSafeString(byteCount: Int) -> String {
        let bytes = (0..<byteCount).map { _ in UInt8.random(in: 0 ... 255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
