import XCTest
@testable import App

final class RoutePlannerTests: XCTestCase {
    // MARK: - Fixtures

    private func makePlanner(beam: Int = 4) -> RoutePlanner {
        RoutePlanner(geo: HaversineGeoDistance(), beamWidth: beam, maxSearchSeconds: 2)
    }

    private func city(_ id: Int64, _ name: String, _ lat: Double, _ lon: Double, hub: Double = 50, stay: Int = 8) -> RoutePlanner.CitySnap {
        RoutePlanner.CitySnap(id: id, name: name, lat: lat, lon: lon, transportHubScore: hub, avgStayHours: stay)
    }

    private func poi(
        _ id: Int64,
        _ name: String,
        weight: Double = 1.0,
        popularity: Double = 0.7,
        duration: Int = 90,
        cats: [String] = ["history"]
    ) -> RoutePlanner.POISnap {
        RoutePlanner.POISnap(
            id: id,
            name: name,
            lat: 0,
            lon: 0,
            weight: weight,
            popularity: popularity,
            visitDurationMin: duration,
            categoryCodes: cats,
            seasonality: nil
        )
    }

    private func standardInput(
        origin: RoutePlanner.CitySnap,
        cities: [RoutePlanner.CitySnap],
        edges: [RoutePlanner.EdgeSnap],
        poisByCity: [Int64: [RoutePlanner.POISnap]],
        tripDays: Int = 3,
        modes: Set<TransportMode> = [.train, .car],
        roundTrip: Bool = false,
        categories: Set<String> = ["history"],
        maxDailyHours: Int = 8
    ) -> RoutePlanner.PlanInput {
        RoutePlanner.PlanInput(
            origin: origin,
            tripDays: tripDays,
            categoryCodes: categories,
            maxDailyTravelMin: maxDailyHours * 60,
            transportModes: modes,
            season: .summer,
            travelStyle: .balanced,
            roundTrip: roundTrip,
            cities: cities,
            edges: edges,
            poisByCity: poisByCity
        )
    }

    // MARK: - Hash & basic geo

    func testHaversineDistanceOrder() {
        let geo = HaversineGeoDistance()
        let dShort = geo.distanceKm(lat1: 55.75, lon1: 37.62, lat2: 56.85, lon2: 35.91)
        let dLong = geo.distanceKm(lat1: 55.75, lon1: 37.62, lat2: 59.93, lon2: 30.33)
        XCTAssertGreaterThan(dLong, dShort)
    }

    func testRequestHashIsCaseAndOrderInsensitive() {
        let a = RequestHash.build(
            originCityId: 1,
            categories: ["history", "Art"],
            tripDays: 3,
            maxDailyTravelHours: 5,
            transportModes: ["car", "train"],
            season: "Summer",
            travelStyle: "balanced"
        )
        let b = RequestHash.build(
            originCityId: 1,
            categories: ["art", "history"],
            tripDays: 3,
            maxDailyTravelHours: 5,
            transportModes: ["train", "car"],
            season: "summer",
            travelStyle: "BALANCED"
        )
        XCTAssertEqual(a, b)
    }

    func testRequestHashChangesOnAlgorithmVersion() {
        let v1 = RequestHash.build(
            originCityId: 1, categories: ["history"], tripDays: 1, maxDailyTravelHours: 8,
            transportModes: ["car"], season: "summer", travelStyle: "balanced",
            isRoundTrip: false, algorithmVersion: "alpha"
        )
        let v2 = RequestHash.build(
            originCityId: 1, categories: ["history"], tripDays: 1, maxDailyTravelHours: 8,
            transportModes: ["car"], season: "summer", travelStyle: "balanced",
            isRoundTrip: false, algorithmVersion: "beta"
        )
        XCTAssertNotEqual(v1, v2)
    }

    // MARK: - Transport catalog

    func testTransportCatalogRejectsImpossibleModes() {
        // Самолёт на 50 км — не годится.
        XCTAssertNil(TransportSpec.travelTimeMinutes(mode: .plane, distanceKm: 50))
        // Пешком 100 км — нельзя.
        XCTAssertNil(TransportSpec.travelTimeMinutes(mode: .walk, distanceKm: 100))
        // Поезд 1500 км — реалистично.
        XCTAssertNotNil(TransportSpec.travelTimeMinutes(mode: .train, distanceKm: 1500))
        // Самолёт 5000 км — реалистично.
        XCTAssertNotNil(TransportSpec.travelTimeMinutes(mode: .plane, distanceKm: 5000))
    }

    func testTransportPlaneIncludesOverhead() {
        // 700 км самолётом ≈ 700/720*60 + 180 = ~58 + 180 ≈ 238.
        let t = TransportSpec.travelTimeMinutes(mode: .plane, distanceKm: 700) ?? 0
        XCTAssertGreaterThan(t, 200)
        XCTAssertLessThan(t, 270)
    }

    // MARK: - Algorithm scenarios

    func testEmptyCategoryCoverageMarksWarning() {
        let moscow = city(1, "Moscow", 55.7558, 37.6173)
        let input = standardInput(
            origin: moscow, cities: [moscow], edges: [], poisByCity: [:],
            tripDays: 1, categories: ["food"]
        )
        let out = makePlanner().plan(input)
        XCTAssertEqual(out.cityIds, [1])
        XCTAssertTrue(out.warnings.contains { $0.code == "no_category_match" })
        XCTAssertEqual(out.coverage, 0)
    }

    func testRepeatedCityProducesDistinctPOIsPerDay() {
        // Одна Москва, 3 дня, 8 POI. Каждый день должен получить свой набор.
        let moscow = city(1, "Moscow", 55.7558, 37.6173)
        let pois = (1...8).map { poi(Int64($0), "Spot \($0)", weight: Double(9 - $0) / 5.0) }
        let input = standardInput(
            origin: moscow, cities: [moscow], edges: [],
            poisByCity: [1: pois], tripDays: 3
        )
        let out = makePlanner().plan(input)
        XCTAssertEqual(out.dayAssignments.count, 3)
        let allIds = out.dayAssignments.flatMap { $0.pois.map(\.id) }
        XCTAssertEqual(allIds.count, Set(allIds).count, "POI duplicated across days: \(allIds)")
    }

    func testDeterministicChainOnEqualScores() {
        // Все рёбра одной длины и веса — алгоритм должен давать одинаковый порядок.
        let origin = city(1, "Origin", 55, 37)
        let a = city(2, "A", 56, 38)
        let b = city(3, "B", 56, 38)
        let c = city(4, "C", 56, 38)
        let edges: [RoutePlanner.EdgeSnap] = [
            .init(from: 1, to: 2, distanceKm: 100, travelTimeMin: 90, modes: [.car], basePenalty: 0),
            .init(from: 1, to: 3, distanceKm: 100, travelTimeMin: 90, modes: [.car], basePenalty: 0),
            .init(from: 1, to: 4, distanceKm: 100, travelTimeMin: 90, modes: [.car], basePenalty: 0),
        ]
        let pois: [Int64: [RoutePlanner.POISnap]] = [
            1: [poi(10, "P1")], 2: [poi(20, "P2")], 3: [poi(30, "P3")], 4: [poi(40, "P4")],
        ]
        let input = standardInput(
            origin: origin, cities: [origin, a, b, c], edges: edges,
            poisByCity: pois, tripDays: 2, modes: [.car]
        )
        let r1 = makePlanner().plan(input)
        let r2 = makePlanner().plan(input)
        XCTAssertEqual(r1.cityIds, r2.cityIds)
        XCTAssertEqual(r1.cityIds.count, 2)
        XCTAssertEqual(r1.cityIds.first, 1)
    }

    func testRoundTripEndsAtOrigin() {
        let origin = city(1, "Origin", 55, 37)
        let a = city(2, "A", 56, 38)
        let edges: [RoutePlanner.EdgeSnap] = [
            .init(from: 1, to: 2, distanceKm: 100, travelTimeMin: 90, modes: [.car], basePenalty: 0),
            .init(from: 2, to: 1, distanceKm: 100, travelTimeMin: 90, modes: [.car], basePenalty: 0),
        ]
        let input = standardInput(
            origin: origin, cities: [origin, a], edges: edges,
            poisByCity: [1: [poi(10, "P1")], 2: [poi(20, "P2")]],
            tripDays: 3, modes: [.car], roundTrip: true
        )
        let out = makePlanner().plan(input)
        XCTAssertEqual(out.cityIds.first, 1)
        XCTAssertEqual(out.cityIds.last, 1)
    }

    func testWalkOnlyCannotChainAcrossCountry() {
        // Только walk + города в 200 км — синтетика не должна разрешать это (walk maxDist = 30).
        let origin = city(1, "Origin", 55, 37)
        let a = city(2, "A", 56.5, 39)
        let input = standardInput(
            origin: origin, cities: [origin, a], edges: [],
            poisByCity: [1: [poi(10, "P1")], 2: [poi(20, "P2")]],
            tripDays: 2, modes: [.walk]
        )
        let out = makePlanner().plan(input)
        XCTAssertEqual(out.cityIds, [1, 1])
        XCTAssertTrue(out.warnings.contains { $0.code == "city_repeated" || $0.code == "single_city_fallback" })
    }

    func testPlaneAllowsLongJumps() {
        let moscow = city(1, "Moscow", 55.7558, 37.6173, hub: 95)
        let vladivostok = city(2, "Vladivostok", 43.1155, 131.8855, hub: 80)
        // Перелёт ~6400 км ≈ 12 часов с overhead — даём суточный лимит 16 часов.
        let input = standardInput(
            origin: moscow, cities: [moscow, vladivostok], edges: [],
            poisByCity: [1: [poi(10, "P1")], 2: [poi(20, "P2")]],
            tripDays: 2, modes: [.plane], maxDailyHours: 16
        )
        let out = makePlanner().plan(input)
        XCTAssertTrue(out.cityIds.contains(2), "Plane should reach Vladivostok, got \(out.cityIds)")
        XCTAssertEqual(out.segments.first?.mode, .plane)
    }

    func testSeasonalityAffectsPOIScore() {
        // Один POI с сильной зимой, другой с сильным летом. Зимой winter > summer.
        let origin = city(1, "Origin", 55, 37)
        let p1 = RoutePlanner.POISnap(
            id: 100, name: "Winter spot", lat: 0, lon: 0, weight: 1, popularity: 1, visitDurationMin: 90,
            categoryCodes: ["history"],
            seasonality: .init(summer: 0.5, autumn: 1, winter: 1.5, spring: 1)
        )
        let p2 = RoutePlanner.POISnap(
            id: 101, name: "Summer spot", lat: 0, lon: 0, weight: 1, popularity: 1, visitDurationMin: 90,
            categoryCodes: ["history"],
            seasonality: .init(summer: 1.5, autumn: 1, winter: 0.5, spring: 1)
        )
        var winterInput = standardInput(
            origin: origin, cities: [origin], edges: [], poisByCity: [1: [p1, p2]], tripDays: 1
        )
        winterInput.season = .winter
        let winterPlan = makePlanner().plan(winterInput)
        XCTAssertEqual(winterPlan.dayAssignments.first?.pois.first?.id, 100)

        var summerInput = winterInput
        summerInput.season = .summer
        let summerPlan = makePlanner().plan(summerInput)
        XCTAssertEqual(summerPlan.dayAssignments.first?.pois.first?.id, 101)
    }

    func testVisitBudgetLimitsPOIs() {
        // 6 POI по 200 минут каждый, бюджет небольшой стиля relaxed → должно остановиться раньше 6.
        let origin = city(1, "Origin", 55, 37)
        let pois = (1...6).map { id in
            poi(Int64(id), "Spot \(id)", weight: 2, duration: 200)
        }
        var input = standardInput(
            origin: origin, cities: [origin], edges: [], poisByCity: [1: pois], tripDays: 1
        )
        input.travelStyle = .relaxed
        let out = makePlanner().plan(input)
        XCTAssertGreaterThanOrEqual(out.dayAssignments.first?.pois.count ?? 0, 1)
        XCTAssertLessThanOrEqual(out.dayAssignments.first?.pois.count ?? 0, 4)
    }

    func testSummaryReadsLikeHumanText() {
        let moscow = city(1, "Moscow", 55.7558, 37.6173, hub: 95)
        let tver = city(2, "Tver", 56.8587, 35.9176, hub: 60)
        let edge = RoutePlanner.EdgeSnap(
            from: 1, to: 2, distanceKm: 180, travelTimeMin: 130, modes: [.train, .car], basePenalty: 0.5
        )
        let input = standardInput(
            origin: moscow, cities: [moscow, tver], edges: [edge],
            poisByCity: [1: [poi(10, "Red Square")], 2: [poi(20, "Tver Spot")]],
            tripDays: 2, modes: [.train, .car]
        )
        let out = makePlanner().plan(input)
        XCTAssertTrue(out.summary.contains("Moscow"))
        XCTAssertTrue(out.summary.contains("Tver"))
        XCTAssertTrue(out.summary.contains("100%") || out.summary.contains("покрытие"))
    }

    func testPickPOIsExcludesIds() {
        let origin = city(1, "Origin", 55, 37)
        let p1 = poi(100, "A")
        let p2 = poi(101, "B", weight: 2)
        let input = standardInput(
            origin: origin, cities: [origin], edges: [], poisByCity: [1: [p1, p2]], tripDays: 1
        )
        let picked = makePlanner().pickPOIs(for: 1, in: input, budgetMin: 600, excluding: [100])
        XCTAssertTrue(picked.allSatisfy { $0.id != 100 })
        XCTAssertTrue(picked.contains { $0.id == 101 })
    }
}
