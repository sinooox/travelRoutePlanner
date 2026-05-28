import Foundation
import Vapor

struct OpenAPIController: Sendable {
    func document(_ req: Request) async throws -> Response {
        let desc = """
        Cities, POI catalog, JWT auth (access + refresh), beam-search route builder.

        **Auth:** Access JWT includes `jti`. `POST /auth/logout` with header `Authorization: Bearer <access>` \
        adds `jti` to the revocation list (access stops working immediately). \
        Send `refresh_token` in body and/or cookie to revoke refresh; at least one of \
        (Bearer access, refresh_token) is required.

        **Routes JSON:** Request/response fields for routes use **snake_case** (e.g. `route_id`, `total_score`, `day_index`).

        **POST /routes/build:** Idempotent per user: same parameters yield the same cached `route_id` (hash of parameters). \
        Set `"force_rebuild": true` to drop the cache entry for this user and compute a new route.

        **422 (`route_transport`):** `trip_days > 1`, в радиусе есть другие города, но из origin нельзя выехать: \
        ни одно ребро не поддерживает выбранные режимы, и запрещены оба синтетических режима (`car`, `train`).
        """
        let root: [String: Any] = [
            "openapi": "3.0.3",
            "info": [
                "title": "Travel Route Planner API",
                "version": "1.0.0",
                "description": desc,
            ],
            "paths": [
                "/healthz": ["get": ["summary": "Liveness probe"]],
                "/readyz": ["get": ["summary": "DB readiness (sample query)"]],
                "/api/v1/auth/register": ["post": ["summary": "Register; returns access + refresh tokens"]],
                "/api/v1/auth/login": ["post": ["summary": "Login"]],
                "/api/v1/auth/refresh": ["post": ["summary": "Rotate refresh → new pair; old refresh invalidated"]],
                "/api/v1/auth/logout": [
                    "post": [
                        "summary": "Revoke refresh (body/cookie) and optionally access (Authorization: Bearer)",
                    ],
                ],
                "/api/v1/auth/me": ["get": ["summary": "Current user; requires Bearer access"]],
                "/api/v1/cities": ["get": ["summary": "List cities; query: q, country, region, limit, offset"]],
                "/api/v1/cities/{cityId}": ["get": ["summary": "City detail + category counts"]],
                "/api/v1/cities/{cityId}/pois": ["get": ["summary": "POIs; query: category, limit, offset"]],
                "/api/v1/routes/build": [
                    "post": [
                        "summary": "Build route (cached per user unless force_rebuild)",
                        "description": "Body: origin_city_id, categories[], trip_days, max_daily_travel_hours, transport_modes[], season, travel_style, optional force_rebuild.",
                    ],
                ],
                "/api/v1/routes": [
                    "get": [
                        "summary": "List my routes",
                        "description": "Query: limit, offset, optional status — filtered in SQL.",
                    ],
                ],
                "/api/v1/routes/{routeId}": ["get": ["summary": "Full route payload"]],
                "/api/v1/routes/{routeId}/rebuild": ["post": ["summary": "Delete route + request and rebuild with merged overrides"]],
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted])
        var headers = HTTPHeaders()
        headers.replaceOrAdd(name: .contentType, value: "application/json")
        return Response(status: .ok, headers: headers, body: .init(data: data))
    }
}
