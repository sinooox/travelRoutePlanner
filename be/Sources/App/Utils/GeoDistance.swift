import Foundation

/// Абстракция расчёта расстояний; позже можно заменить реализацию на PostGIS без смены сервисного API.
protocol GeoDistanceCalculating: Sendable {
    func distanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double
}

/// Haversine на сфере WGS84 (км).
struct HaversineGeoDistance: GeoDistanceCalculating {
    private let earthRadiusKm = 6371.0

    func distanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let φ1 = lat1 * .pi / 180
        let φ2 = lat2 * .pi / 180
        let Δφ = (lat2 - lat1) * .pi / 180
        let Δλ = (lon2 - lon1) * .pi / 180

        let a = sin(Δφ / 2) * sin(Δφ / 2) + cos(φ1) * cos(φ2) * sin(Δλ / 2) * sin(Δλ / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusKm * c
    }
}
