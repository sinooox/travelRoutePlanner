import XCTest
@testable import TravelRoutePlanner

final class DecodingTests: XCTestCase {
    func testDecodeRouteBuildResponseWithNewFields() throws {
        let json = """
        {
          "route_id": "18D0495B-C0AC-440C-8927-8EC4A6DBEC2B",
          "status": "done",
          "total_score": 0.74,
          "coverage": 0.65,
          "explanation": "Маршрут на 1 дн., города: Moscow; покрытие интересов: 65%",
          "warnings": [{ "code": "low_coverage", "message": "Точек по интересам мало" }],
          "cities": [
            {
              "city_id": 1,
              "name": "Moscow",
              "stay_hours": 8,
              "pois": [
                {
                  "id": 1,
                  "visit_duration_min": 90,
                  "popularity": 1,
                  "name": "Red Square",
                  "weight": 1.2,
                  "categories": ["history"],
                  "lon": 37.62,
                  "lat": 55.75
                }
              ]
            }
          ],
          "segments": [],
          "days": [
            { "city_id": 1, "pois": [], "day_index": 1 }
          ]
        }
        """.data(using: .utf8)!

        let res = try JSONCoding.apiDecoder.decode(RouteBuildResponse.self, from: json)
        XCTAssertEqual(res.routeId.uuidString.lowercased(), "18d0495b-c0ac-440c-8927-8ec4a6dbec2b")
        XCTAssertEqual(res.cities.first?.cityId, 1)
        XCTAssertEqual(res.cities.first?.pois.first?.visitDurationMin, 90)
        XCTAssertEqual(res.days.first?.dayIndex, 1)
        XCTAssertEqual(res.coverage, 0.65, accuracy: 0.001)
        XCTAssertEqual(res.warnings.first?.code, "low_coverage")
        XCTAssertTrue(res.explanation.contains("Moscow"))
    }

    /// Backward compatibility: ответы без новых полей должны декодироваться с дефолтами.
    func testDecodeLegacyRouteBuildResponse() throws {
        let json = """
        {
          "route_id": "18D0495B-C0AC-440C-8927-8EC4A6DBEC2B",
          "status": "done",
          "total_score": 0.5,
          "cities": [],
          "segments": [],
          "days": []
        }
        """.data(using: .utf8)!
        let res = try JSONCoding.apiDecoder.decode(RouteBuildResponse.self, from: json)
        XCTAssertEqual(res.coverage, 0)
        XCTAssertEqual(res.explanation, "")
        XCTAssertTrue(res.warnings.isEmpty)
    }

    func testJWTExpirationParsesVaporStyleExp() {
        let payload = #"{"exp":2000000000}"#
        let b64 = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let token = "x.\(b64).sig"
        let d = JWTExpiration.expirationDate(accessToken: token)
        XCTAssertEqual(d?.timeIntervalSince1970 ?? 0, 2_000_000_000, accuracy: 0.01)
    }

    func testTransportModeOptionMapsToBackend() {
        XCTAssertEqual(TransportModeOption.car.rawValue, "car")
        XCTAssertEqual(TransportModeOption.plane.rawValue, "plane")
        XCTAssertEqual(TransportModeOption.allCases.count, 8)
    }

    func testSeasonInferenceFromDate() {
        let cal = Calendar(identifier: .gregorian)
        XCTAssertEqual(SeasonOption.current(at: cal.date(from: DateComponents(year: 2026, month: 1))!), .winter)
        XCTAssertEqual(SeasonOption.current(at: cal.date(from: DateComponents(year: 2026, month: 4))!), .spring)
        XCTAssertEqual(SeasonOption.current(at: cal.date(from: DateComponents(year: 2026, month: 7))!), .summer)
        XCTAssertEqual(SeasonOption.current(at: cal.date(from: DateComponents(year: 2026, month: 10))!), .autumn)
    }
}
