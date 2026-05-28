import Foundation

/// Lightweight consistency checks between nested route fields (client-side sanity; backend remains source of truth).
enum RouteAnalyzer {
    static func warnings(for route: RouteBuildResponse) -> [String] {
        var w: [String] = []

        let sortedDays = route.days.sorted { $0.dayIndex < $1.dayIndex }
        let dayIndices = sortedDays.map(\.dayIndex)
        if Set(dayIndices).count != dayIndices.count {
            w.append("В ответе есть дублирующиеся значения day_index.")
        }

        if let firstDay = sortedDays.first, let firstBlock = route.cities.first {
            if firstDay.cityId != firstBlock.cityId {
                w.append(
                    "city_id первого дня (\(firstDay.cityId)) не совпадает с первым городским блоком (\(firstBlock.cityId))."
                )
            }
        }

        if !route.segments.isEmpty {
            for (i, seg) in route.segments.enumerated() where i + 1 < route.segments.count {
                let next = route.segments[i + 1]
                if seg.toCityId != next.fromCityId {
                    w.append(
                        "Сегменты \(i + 1)→\(i + 2): to_city_id \(seg.toCityId) не равен следующему from_city_id \(next.fromCityId)."
                    )
                }
            }
        }

        if let maxD = dayIndices.max(), !dayIndices.isEmpty {
            let expected = Set(1...maxD)
            if Set(dayIndices) != expected {
                w.append("Индексы дней \(Set(dayIndices)) не образуют диапазон 1...\(maxD).")
            }
        }

        return w
    }
}
