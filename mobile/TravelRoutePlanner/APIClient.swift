import Foundation

actor APIClient {
    private let baseURL: URL
    private let urlSession: URLSession
    private let keychain: KeychainStore

    init(
        baseURL: URL = APIConfiguration.apiV1Base,
        urlSession: URLSession = .shared,
        keychain: KeychainStore = KeychainStore()
    ) {
        self.baseURL = baseURL
        self.urlSession = urlSession
        self.keychain = keychain
    }

    nonisolated func hasStoredSession() -> Bool {
        keychain.loadTokens() != nil
    }

    func currentAccessToken() -> String? {
        keychain.loadTokens()?.accessToken
    }

    func clearSession() {
        keychain.clearTokens()
    }

    func saveSession(from response: TokenResponse) throws {
        try keychain.saveTokens(.init(accessToken: response.accessToken, refreshToken: response.refreshToken))
    }

    func ensureFreshAccessToken(leeway: TimeInterval = 60) async throws {
        guard let tokens = keychain.loadTokens() else { return }
        guard let exp = JWTExpiration.expirationDate(accessToken: tokens.accessToken) else {
            // Cannot read exp: rely on 401 + refresh rather than refreshing every request.
            return
        }
        if exp.timeIntervalSinceNow > leeway { return }
        try await refreshTokens()
    }

    func register(email: String, password: String, fullName: String, persistTokens: Bool = true) async throws -> TokenResponse {
        let data = try JSONCoding.apiEncoder.encode(RegisterRequest(email: email, password: password, fullName: fullName))
        let res: TokenResponse = try await sendWithout401Retry(
            method: "POST",
            path: "auth/register",
            query: nil,
            jsonBody: data,
            auth: .none
        )
        if persistTokens {
            try saveSession(from: res)
        }
        return res
    }

    func login(email: String, password: String) async throws -> TokenResponse {
        let data = try JSONCoding.apiEncoder.encode(LoginRequest(email: email, password: password))
        let res: TokenResponse = try await sendWithout401Retry(
            method: "POST",
            path: "auth/login",
            query: nil,
            jsonBody: data,
            auth: .none
        )
        try saveSession(from: res)
        return res
    }

    func logout() async throws {
        guard let tokens = keychain.loadTokens() else {
            clearSession()
            return
        }
        let body = try JSONCoding.apiEncoder.encode(LogoutBody(refreshToken: tokens.refreshToken))
        _ = try? await sendNoContent(
            method: "POST",
            path: "auth/logout",
            jsonBody: body,
            accessToken: tokens.accessToken,
            allowedStatuses: [204, 400, 401]
        )
        clearSession()
    }

    private struct LogoutBody: Encodable {
        let refreshToken: String
        enum CodingKeys: String, CodingKey {
            case refreshToken = "refresh_token"
        }
    }

    func me() async throws -> UserProfile {
        try await ensureFreshAccessToken()
        return try await sendWith401Retry(
            method: "GET",
            path: "auth/me",
            query: nil,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func cities(q: String?, country: String?, region: String?, limit: Int, offset: Int) async throws -> PaginatedCities {
        try await ensureFreshAccessToken()
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let q, !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        if let country, !country.isEmpty { items.append(URLQueryItem(name: "country", value: country)) }
        if let region, !region.isEmpty { items.append(URLQueryItem(name: "region", value: region)) }
        return try await sendWith401Retry(
            method: "GET",
            path: "cities",
            query: items,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func city(id: Int64) async throws -> CityDetail {
        try await ensureFreshAccessToken()
        return try await sendWith401Retry(
            method: "GET",
            path: "cities/\(id)",
            query: nil,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func pois(cityId: Int64, category: String?, limit: Int, offset: Int) async throws -> PaginatedPOIs {
        try await ensureFreshAccessToken()
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let category, !category.isEmpty { items.append(URLQueryItem(name: "category", value: category)) }
        return try await sendWith401Retry(
            method: "GET",
            path: "cities/\(cityId)/pois",
            query: items,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func buildRoute(_ body: RouteBuildRequest) async throws -> RouteBuildResponse {
        try await ensureFreshAccessToken()
        let data = try JSONCoding.apiEncoder.encode(body)
        return try await sendWith401Retry(
            method: "POST",
            path: "routes/build",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    func routes(status: String?, savedOnly: Bool? = nil, limit: Int, offset: Int) async throws -> [RouteListItem] {
        try await ensureFreshAccessToken()
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        if let savedOnly { items.append(URLQueryItem(name: "saved", value: savedOnly ? "true" : "false")) }
        return try await sendWith401Retry(
            method: "GET",
            path: "routes",
            query: items,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func route(id: UUID) async throws -> RouteBuildResponse {
        try await ensureFreshAccessToken()
        return try await sendWith401Retry(
            method: "GET",
            path: "routes/\(id.uuidString)",
            query: nil,
            jsonBody: nil,
            auth: .bearer
        )
    }

    func rebuildRoute(id: UUID, overrides: RouteRebuildBody) async throws -> RouteBuildResponse {
        try await ensureFreshAccessToken()
        let data: Data? = overrides.isEmpty ? nil : try JSONCoding.apiEncoder.encode(overrides)
        return try await sendWith401Retry(
            method: "POST",
            path: "routes/\(id.uuidString)/rebuild",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    func saveRoute(id: UUID) async throws {
        try await ensureFreshAccessToken()
        guard let token = keychain.loadTokens()?.accessToken else { throw APIClientError.sessionEnded }
        try await sendNoContent(
            method: "POST",
            path: "routes/\(id.uuidString)/save",
            jsonBody: nil,
            accessToken: token,
            allowedStatuses: [200, 204]
        )
    }

    func unsaveRoute(id: UUID) async throws {
        try await ensureFreshAccessToken()
        guard let token = keychain.loadTokens()?.accessToken else { throw APIClientError.sessionEnded }
        try await sendNoContent(
            method: "DELETE",
            path: "routes/\(id.uuidString)/save",
            jsonBody: nil,
            accessToken: token,
            allowedStatuses: [200, 204]
        )
    }

    /// Rotates tokens using the stored refresh token (same as proactive / 401 recovery path).
    func refreshUsingStoredRefreshToken() async throws {
        try await refreshTokens()
    }

    func adminUsers() async throws -> [UserProfile] {
        try await ensureFreshAccessToken()
        return try await sendWith401Retry(method: "GET", path: "admin/users", query: nil, jsonBody: nil, auth: .bearer)
    }

    func adminUpdateUserRole(userId: UUID, role: String) async throws -> UserProfile {
        try await ensureFreshAccessToken()
        let data = try JSONCoding.apiEncoder.encode(AdminUpdateUserRoleRequest(role: role))
        return try await sendWith401Retry(
            method: "PATCH",
            path: "admin/users/\(userId.uuidString)/role",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    func adminCreateCity(_ body: AdminCreateCityRequest) async throws -> CitySummary {
        try await ensureFreshAccessToken()
        let data = try JSONCoding.apiEncoder.encode(body)
        return try await sendWith401Retry(
            method: "POST",
            path: "admin/cities",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    func adminCreatePOI(_ body: AdminCreatePOIRequest) async throws -> POI {
        try await ensureFreshAccessToken()
        let data = try JSONCoding.apiEncoder.encode(body)
        return try await sendWith401Retry(
            method: "POST",
            path: "admin/pois",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    func adminUpdatePOI(id: Int64, _ body: AdminUpdatePOIRequest) async throws -> POI {
        try await ensureFreshAccessToken()
        let data = try JSONCoding.apiEncoder.encode(body)
        return try await sendWith401Retry(
            method: "PATCH",
            path: "admin/pois/\(id)",
            query: nil,
            jsonBody: data,
            auth: .bearer
        )
    }

    private enum AuthHeader {
        case none
        case bearer
    }


    private func refreshTokens() async throws {
        guard let refresh = keychain.loadTokens()?.refreshToken else {
            throw APIClientError.missingRefreshToken
        }
        let data = try JSONCoding.apiEncoder.encode(RefreshRequest(refreshToken: refresh))
        let res: TokenResponse = try await sendWithout401Retry(
            method: "POST",
            path: "auth/refresh",
            query: nil,
            jsonBody: data,
            auth: .none
        )
        try saveSession(from: res)
    }

    private func sendWith401Retry<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem]?,
        jsonBody: Data?,
        auth: AuthHeader
    ) async throws -> T {
        try await performWith401Retry {
            try await self.sendOnce(
                method: method,
                path: path,
                query: query,
                jsonBody: jsonBody,
                auth: auth
            )
        }
    }

    private func sendWithout401Retry<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem]?,
        jsonBody: Data?,
        auth: AuthHeader
    ) async throws -> T {
        try await sendOnce(
            method: method,
            path: path,
            query: query,
            jsonBody: jsonBody,
            auth: auth
        )
    }

    private func sendNoContent(
        method: String,
        path: String,
        jsonBody: Data?,
        accessToken: String,
        allowedStatuses: Set<Int>
    ) async throws {
        let url = try makeURL(path: path, query: nil)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = jsonBody
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await urlSession.data(for: req)
        } catch {
            throw APIClientError.transport(underlying: error)
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard allowedStatuses.contains(code) else {
            throw try decodeHTTPError(status: code, data: data)
        }
    }

    private func performWith401Retry<T: Decodable>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch {
            guard case APIClientError.httpStatus(401, _) = error else { throw error }
            do {
                try await refreshTokens()
                return try await work()
            } catch {
                clearSession()
                throw APIClientError.sessionEnded
            }
        }
    }

    private func sendOnce<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem]?,
        jsonBody: Data?,
        auth: AuthHeader
    ) async throws -> T {
        let url = try makeURL(path: path, query: query)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if jsonBody != nil {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        switch auth {
        case .none: break
        case .bearer:
            guard let token = keychain.loadTokens()?.accessToken else {
                throw APIClientError.sessionEnded
            }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = jsonBody
        // Идемпотентные методы (GET/HEAD) безопасно ретраить при transport-сбоях.
        let isIdempotent = ["GET", "HEAD"].contains(method.uppercased())
        let (data, resp) = try await performWithRetries(
            request: req,
            attempts: isIdempotent ? 3 : 1
        )
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard (200...299).contains(code) else {
            throw try decodeHTTPError(status: code, data: data)
        }
        do {
            return try JSONCoding.apiDecoder.decode(T.self, from: data)
        } catch {
            let snippet = String(data: data.prefix(512), encoding: .utf8)
            throw APIClientError.decoding(underlying: error, bodySnippet: snippet)
        }
    }

    private func performWithRetries(request: URLRequest, attempts: Int) async throws -> (Data, URLResponse) {
        var lastError: Error?
        for attempt in 0..<max(1, attempts) {
            do {
                return try await urlSession.data(for: request)
            } catch {
                lastError = error
                // Backoff: 200ms, 600ms.
                let delayMs = UInt64((attempt + 1) * 400 - 200) * 1_000_000
                try? await Task.sleep(nanoseconds: delayMs)
            }
        }
        throw APIClientError.transport(underlying: lastError ?? URLError(.unknown))
    }

    private func makeURL(path: String, query: [URLQueryItem]?) throws -> URL {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let fullPath = ((baseURL.path as NSString).appendingPathComponent(trimmed)) as String
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        guard var components = c else { throw APIClientError.invalidURL }
        components.path = fullPath.hasPrefix("/") ? fullPath : "/" + fullPath
        components.queryItems = query
        guard let url = components.url else { throw APIClientError.invalidURL }
        return url
    }

    private func decodeHTTPError(status: Int, data: Data) throws -> Error {
        if let env = try? JSONCoding.apiDecoder.decode(APIErrorEnvelope.self, from: data) {
            return APIClientError.httpStatus(status, env.error)
        }
        return APIClientError.httpStatus(status, nil)
    }
}
