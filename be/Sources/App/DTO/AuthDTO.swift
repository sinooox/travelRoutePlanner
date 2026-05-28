import Vapor

struct RegisterRequest: Content {
    var email: String
    var password: String
    var fullName: String

    enum CodingKeys: String, CodingKey {
        case email
        case password
        case fullName = "full_name"
    }

    func validate() throws {
        guard email.contains("@"), email.count >= 5 else {
            throw APIError(.badRequest, code: "validation", message: "Invalid email")
        }
        guard password.count >= 8 else {
            throw APIError(.badRequest, code: "validation", message: "Password must be at least 8 characters")
        }
        guard !fullName.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw APIError(.badRequest, code: "validation", message: "full_name is required")
        }
    }
}

struct LoginRequest: Content {
    var email: String
    var password: String
}

struct RefreshRequest: Content {
    var refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

struct TokenResponse: Content {
    var user: UserDTO
    var accessToken: String
    var refreshToken: String
    var tokenType: String
    var expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case user
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
}

struct UserDTO: Content {
    var id: UUID
    var email: String
    var fullName: String
    var role: String

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case fullName = "full_name"
        case role
    }
}

extension UserDTO {
    init(from user: User) throws {
        guard let id = user.id else {
            throw APIError(.internalServerError, code: "user", message: "Missing user id")
        }
        self.init(id: id, email: user.email, fullName: user.fullName, role: user.role)
    }
}
