import Fluent
import Foundation
import Vapor

/// Сохраняет результат планирования в БД одной транзакцией.
struct RoutePersister: Sendable {
    func persist(
        normalized: NormalizedRouteRequest,
        userId: UUID,
        plan: RoutePlanner.PlannedRoute,
        on db: any Database
    ) async throws -> UUID {
        let request = RouteRequest(
            userID: userId,
            originCityID: normalized.originCityId,
            categories: normalized.categories,
            tripDays: normalized.tripDays,
            maxDailyTravelHours: normalized.maxDailyTravelHours,
            transportModes: normalized.transportModes.map(\.rawValue).sorted(),
            season: normalized.season.rawValue,
            travelStyle: normalized.travelStyle.rawValue,
            isRoundTrip: normalized.isRoundTrip,
            requestHash: normalized.requestHash,
            status: "done"
        )
        return try await db.transaction { tdb -> UUID in
            try await request.save(on: tdb)
            guard let requestId = request.id else {
                throw APIError(.internalServerError, code: "route", message: "Request id missing after save")
            }
            let summary = RouteSummaryJSON(
                cityOrder: plan.cityIds,
                algorithmVersion: plan.algorithmVersion,
                explanation: plan.summary,
                coverage: plan.coverage,
                warnings: plan.warnings.map { SummaryWarning(code: $0.code, message: $0.message) }
            )
            let route = Route(
                requestID: requestId,
                userID: userId,
                totalScore: plan.totalScore,
                totalTravelTimeMin: plan.totalTravelMin,
                totalDays: normalized.tripDays,
                summary: summary,
                isSaved: false
            )
            try await route.save(on: tdb)
            guard let routeId = route.id else {
                throw APIError(.internalServerError, code: "route", message: "Route id missing after save")
            }

            for seg in plan.segments {
                try await RouteSegment(
                    routeID: routeId,
                    fromCityID: seg.from,
                    toCityID: seg.to,
                    distanceKm: seg.distanceKm,
                    travelTimeMin: seg.travelMin,
                    transportMode: seg.mode.rawValue
                ).save(on: tdb)
            }

            for day in plan.dayAssignments {
                let stay = plan.cityStayHours[day.cityId] ?? 8
                let routeDay = RouteDay(
                    routeID: routeId,
                    dayIndex: day.day,
                    cityID: day.cityId,
                    stayHours: stay
                )
                try await routeDay.save(on: tdb)
                guard let routeDayId = routeDay.id else { continue }
                for (index, poi) in day.pois.enumerated() {
                    try await RouteDayPOI(
                        routeDayID: routeDayId,
                        poiID: poi.id,
                        sortOrder: index + 1
                    ).save(on: tdb)
                }
            }
            return routeId
        }
    }
}
