import XCTest
@testable import TravelRoutePlanner

final class TravelRoutePlannerTests: XCTestCase {
    func testRouteRebuildBodyEncodesOnlyPresentFields() throws {
        var body = RouteRebuildBody()
        body.tripDays = 5
        let data = try JSONCoding.apiEncoder.encode(body)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(obj?["trip_days"] as? Int, 5)
        XCTAssertNil(obj?["season"])
    }
}
