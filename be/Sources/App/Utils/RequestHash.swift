import Crypto
import Foundation

enum RequestHash {
    /// Стабильный хэш параметров построения. Включает версию алгоритма, чтобы
    /// при апгрейде логики кэш автоматически инвалидировался. `force_rebuild`
    /// в хэш не входит — это поведенческий флаг, а не часть запроса.
    static func build(
        originCityId: Int64,
        categories: [String],
        tripDays: Int,
        maxDailyTravelHours: Int,
        transportModes: [String],
        season: String,
        travelStyle: String,
        isRoundTrip: Bool = false,
        algorithmVersion: String = RouteAlgorithmVersion.current
    ) -> String {
        let normalizedCategories = Set(categories.map { $0.lowercased() }).sorted().joined(separator: ",")
        let normalizedModes = Set(transportModes.map { $0.lowercased() }).sorted().joined(separator: ",")
        let raw =
            "\(originCityId)|\(normalizedCategories)|\(tripDays)|\(maxDailyTravelHours)|"
            + "\(normalizedModes)|\(season.lowercased())|\(travelStyle.lowercased())|"
            + "\(isRoundTrip)|\(algorithmVersion)"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
