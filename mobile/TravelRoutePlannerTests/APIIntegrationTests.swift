import XCTest
@testable import TravelRoutePlanner

/// Hits the Docker backend at `APIConfiguration` (simulator → host machine localhost).
final class APIIntegrationTests: XCTestCase {
    private func makeClient() -> APIClient {
        let kc = KeychainStore(service: "com.travelrouteplanner.integration.\(UUID().uuidString)")
        return APIClient(keychain: kc)
    }

    func testHealthEndpointsReachable() async throws {
        let base = APIConfiguration.hostBase
        let (d1, r1) = try await URLSession.shared.data(from: base.appendingPathComponent("healthz"))
        XCTAssertEqual((r1 as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(d1.isEmpty)
        let (_, r2) = try await URLSession.shared.data(from: base.appendingPathComponent("readyz"))
        XCTAssertEqual((r2 as? HTTPURLResponse)?.statusCode, 200)
    }

    func testLoginInvalidCredentialsReturnsAPIErrorNotDecoding() async throws {
        let client = makeClient()
        do {
            _ = try await client.login(email: "definitely-missing-user@test.local", password: "password123")
            XCTFail("Expected login to fail")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 401)
                XCTAssertEqual(body?.code, "invalid_credentials")
            } else {
                XCTFail("Wrong error type: \(e)")
            }
        }
    }

    func testRegisterDuplicateEmail() async throws {
        let client = makeClient()
        let email = "dup-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "Dup User")
        do {
            _ = try await client.register(email: email, password: "password123", fullName: "Dup User 2")
            XCTFail("Expected duplicate email error")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 409)
                XCTAssertEqual(body?.code, "email_taken")
            } else {
                XCTFail("Wrong error: \(e)")
            }
        }
    }

    func testRefreshTokenRoundTrip() async throws {
        let client = makeClient()
        let email = "ref-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "Ref User")
        try await client.refreshUsingStoredRefreshToken()
        let me = try await client.me()
        XCTAssertEqual(me.email.lowercased(), email.lowercased())
    }

    func testRefreshWithBadTokenFails() async throws {
        let kc = KeychainStore(service: "com.travelrouteplanner.integration.\(UUID().uuidString)")
        let client = APIClient(keychain: kc)
        try kc.saveTokens(.init(accessToken: "x.y.z", refreshToken: "not-a-real-refresh-token"))
        do {
            try await client.refreshUsingStoredRefreshToken()
            XCTFail("Expected refresh to fail")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 401)
                XCTAssertEqual(body?.code, "refresh_invalid")
            } else {
                XCTFail("Wrong error: \(e)")
            }
        }
    }

    func testCitiesPagination() async throws {
        let client = makeClient()
        let email = "city-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "City User")
        let p1 = try await client.cities(q: nil, country: nil, region: nil, limit: 1, offset: 0)
        XCTAssertEqual(p1.items.count, 1)
        let p2 = try await client.cities(q: nil, country: nil, region: nil, limit: 1, offset: 1)
        XCTAssertEqual(p2.items.count, 1)
        XCTAssertNotEqual(p1.items[0].id, p2.items[0].id)
    }

    func testCityNotFound() async throws {
        let client = makeClient()
        let email = "nf-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "NF")
        do {
            _ = try await client.city(id: 99_999_999_999)
            XCTFail("Expected 404")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 404)
                XCTAssertEqual(body?.code, "city")
            } else {
                XCTFail("Wrong error: \(e)")
            }
        }
    }

    func testBuildRouteAndFetchAndList() async throws {
        let client = makeClient()
        let email = "rt-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "Route User")
        let built = try await client.buildRoute(
            RouteBuildRequest(
                originCityId: 1,
                categories: ["history"],
                tripDays: 1,
                maxDailyTravelHours: 8,
                transportModes: ["train", "car"],
                season: "summer",
                travelStyle: "balanced",
                forceRebuild: false
            )
        )
        XCTAssertFalse(built.routeId.uuidString.isEmpty)
        let again = try await client.route(id: built.routeId)
        XCTAssertEqual(again.routeId, built.routeId)
        let list = try await client.routes(status: nil, limit: 20, offset: 0)
        XCTAssertTrue(list.contains { $0.routeId == built.routeId })
        let warnings = RouteAnalyzer.warnings(for: built)
        XCTAssertTrue(
            warnings.isEmpty,
            "Expected no consistency warnings for demo route, got: \(warnings)"
        )
    }

    func testRebuildRouteReturnsNewOrSameRouteId() async throws {
        let client = makeClient()
        let email = "rb-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "Rebuild User")
        let first = try await client.buildRoute(
            RouteBuildRequest(
                originCityId: 1,
                categories: ["history"],
                tripDays: 1,
                maxDailyTravelHours: 8,
                transportModes: ["train", "car"],
                season: "summer",
                travelStyle: "balanced",
                forceRebuild: false
            )
        )
        let rebuilt = try await client.rebuildRoute(id: first.routeId, overrides: RouteRebuildBody())
        XCTAssertEqual(rebuilt.status, "done")
        XCTAssertFalse(rebuilt.cities.isEmpty)
    }

    func testRouteNotFound() async throws {
        let client = makeClient()
        let email = "rnf-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "RNF")
        let fake = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        do {
            _ = try await client.route(id: fake)
            XCTFail("Expected 404")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 404)
                XCTAssertEqual(body?.code, "route")
            } else {
                XCTFail("Wrong error: \(e)")
            }
        }
    }

    func testInvalidTransportModeOnBuild() async throws {
        let client = makeClient()
        let email = "iv-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "IV")
        do {
            _ = try await client.buildRoute(
                RouteBuildRequest(
                    originCityId: 1,
                    categories: ["history"],
                    tripDays: 1,
                    maxDailyTravelHours: 8,
                    transportModes: ["warp"],
                    season: "summer",
                    travelStyle: "balanced",
                    forceRebuild: false
                )
            )
            XCTFail("Expected validation error")
        } catch let e as APIClientError {
            if case let .httpStatus(code, body) = e {
                XCTAssertEqual(code, 400)
                XCTAssertEqual(body?.code, "validation")
            } else {
                XCTFail("Wrong error: \(e)")
            }
        }
    }

    func testLogoutRevokesSessionThenMeFails() async throws {
        let client = makeClient()
        let email = "lo-\(UUID().uuidString.lowercased())@test.local"
        _ = try await client.register(email: email, password: "password123", fullName: "LO")
        try await client.logout()
        do {
            _ = try await client.me()
            XCTFail("Expected session ended or unauthorized")
        } catch let e as APIClientError {
            if case .sessionEnded = e {} else {
                XCTFail("Expected sessionEnded after logout, got \(e)")
            }
        }
    }

    func testKeychainSessionSurvivesNewAPIClientInstance() async throws {
        let svc = "com.travelrouteplanner.integration.persist-\(UUID().uuidString)"
        let kc = KeychainStore(service: svc)
        let email = "ks-\(UUID().uuidString.lowercased())@test.local"
        var client = APIClient(keychain: kc)
        _ = try await client.register(email: email, password: "password123", fullName: "KS")
        client = APIClient(keychain: kc)
        XCTAssertTrue(client.hasStoredSession())
        let profile = try await client.me()
        XCTAssertEqual(profile.email.lowercased(), email.lowercased())
        try await client.logout()
        let after = APIClient(keychain: kc)
        XCTAssertFalse(after.hasStoredSession())
    }
}
