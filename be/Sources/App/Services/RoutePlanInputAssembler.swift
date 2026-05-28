import Fluent
import FluentSQL
import Foundation
import Vapor

/// Собирает доменный `PlanInput` из БД: одним запросом тянет город старта,
/// затем по радиусу — города и POI с категориями, и все рёбра между релевантными
/// городами. Использует SQL фильтр по bounding box, чтобы не перекачивать всю таблицу.
struct RoutePlanInputAssembler: Sendable {
    let geo: any GeoDistanceCalculating

    init(geo: any GeoDistanceCalculating = HaversineGeoDistance()) {
        self.geo = geo
    }

    func assemble(
        normalized: NormalizedRouteRequest,
        on db: any Database
    ) async throws -> RoutePlanner.PlanInput {
        guard let origin = try await City.find(normalized.originCityId, on: db),
              let originId = origin.id
        else {
            throw APIError(.notFound, code: "city", message: "Origin city not found")
        }
        let originSnap = RoutePlanner.CitySnap(
            id: originId,
            name: origin.name,
            lat: origin.lat,
            lon: origin.lon,
            transportHubScore: origin.transportHubScore,
            avgStayHours: origin.avgStayHours
        )

        // Радиус по той же формуле, что в планировщике, чтобы не загружать лишние города.
        let maxRadiusKm = min(12_000, 700 + Double(normalized.tripDays) * 800)
        let cities = try await fetchCitiesInRadius(origin: origin, radiusKm: maxRadiusKm, on: db)
        let snaps: [RoutePlanner.CitySnap] = cities.compactMap { c in
            guard let id = c.id else { return nil }
            return RoutePlanner.CitySnap(
                id: id,
                name: c.name,
                lat: c.lat,
                lon: c.lon,
                transportHubScore: c.transportHubScore,
                avgStayHours: c.avgStayHours
            )
        }

        let cityIds = snaps.map(\.id)
        let edgeSnaps = try await fetchEdges(cityIds: cityIds, on: db)
        let poiMap = try await fetchPOIs(cityIds: cityIds, on: db)

        return RoutePlanner.PlanInput(
            origin: originSnap,
            tripDays: normalized.tripDays,
            categoryCodes: Set(normalized.categories.map { $0.lowercased() }),
            maxDailyTravelMin: normalized.maxDailyTravelHours * 60,
            transportModes: normalized.transportModes,
            season: normalized.season,
            travelStyle: normalized.travelStyle,
            roundTrip: normalized.isRoundTrip,
            cities: snaps,
            edges: edgeSnaps,
            poisByCity: poiMap
        )
    }

    // MARK: - Private fetchers

    private func fetchCitiesInRadius(
        origin: City,
        radiusKm: Double,
        on db: any Database
    ) async throws -> [City] {
        // Bounding-box фильтр в SQL: грубое приближение по широте/долготе.
        // 1 градус широты ≈ 111 км; 1 градус долготы ≈ 111 * cos(lat) км.
        let dLat = radiusKm / 111.0
        let cosLat = max(0.05, cos(origin.lat * .pi / 180))
        let dLon = radiusKm / (111.0 * cosLat)
        let minLat = origin.lat - dLat
        let maxLat = origin.lat + dLat
        let minLon = origin.lon - dLon
        let maxLon = origin.lon + dLon

        let candidates = try await City.query(on: db)
            .filter(\.$lat >= minLat)
            .filter(\.$lat <= maxLat)
            .filter(\.$lon >= minLon)
            .filter(\.$lon <= maxLon)
            .all()

        // Уточняющий haversine-фильтр поверх bounding box.
        return candidates.filter { c in
            let d = geo.distanceKm(lat1: origin.lat, lon1: origin.lon, lat2: c.lat, lon2: c.lon)
            return d <= radiusKm
        }
    }

    private func fetchEdges(
        cityIds: [Int64],
        on db: any Database
    ) async throws -> [RoutePlanner.EdgeSnap] {
        guard !cityIds.isEmpty else { return [] }
        let edges = try await CityEdge.query(on: db)
            .group(.and) { q in
                q.filter(\.$id.$fromCity.$id ~~ cityIds)
                q.filter(\.$id.$toCity.$id ~~ cityIds)
            }
            .all()
        return edges.compactMap { edge in
            guard let comp = edge.id else { return nil }
            let modes = edge.transportModes.compactMap { TransportMode(rawValue: $0.lowercased()) }
            guard !modes.isEmpty else { return nil }
            return RoutePlanner.EdgeSnap(
                from: comp.$fromCity.id,
                to: comp.$toCity.id,
                distanceKm: edge.distanceKm,
                travelTimeMin: edge.travelTimeMin,
                modes: modes,
                basePenalty: edge.basePenalty
            )
        }
    }

    private func fetchPOIs(
        cityIds: [Int64],
        on db: any Database
    ) async throws -> [Int64: [RoutePlanner.POISnap]] {
        guard !cityIds.isEmpty else { return [:] }
        let pois = try await POI.query(on: db)
            .filter(\.$city.$id ~~ cityIds)
            .with(\.$categories)
            .all()
        var map: [Int64: [RoutePlanner.POISnap]] = [:]
        map.reserveCapacity(cityIds.count)
        for p in pois {
            guard let pid = p.id else { continue }
            let cid = p.$city.id
            let codes = p.categories.map { $0.code.lowercased() }
            let snap = RoutePlanner.POISnap(
                id: pid,
                name: p.name,
                lat: p.lat,
                lon: p.lon,
                weight: p.weight,
                popularity: p.popularity,
                visitDurationMin: p.visitDurationMin,
                categoryCodes: codes,
                seasonality: p.seasonality?.asPlannerFactors()
            )
            map[cid, default: []].append(snap)
        }
        return map
    }
}
