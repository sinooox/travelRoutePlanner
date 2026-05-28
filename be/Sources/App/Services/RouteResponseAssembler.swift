import Fluent
import Foundation
import Vapor

/// Собирает API-ответ `RouteBuildResponse` из БД (по `routeId`).
struct RouteResponseAssembler: Sendable {
    func assemble(routeId: UUID, on db: any Database) async throws -> RouteBuildResponse {
        guard let route = try await Route.find(routeId, on: db) else {
            throw APIError(.notFound, code: "route", message: "Route not found")
        }
        let days = try await RouteDay.query(on: db)
            .filter(\.$route.$id == routeId)
            .sort(\.$dayIndex)
            .with(\.$city)
            .with(\.$pois) { day in
                day.with(\.$poi) { poi in
                    poi.with(\.$categories)
                }
            }
            .all()

        var cityBlocks: [RouteCityBlock] = []
        var dayDtos: [DayPlanDTO] = []
        cityBlocks.reserveCapacity(days.count)
        dayDtos.reserveCapacity(days.count)

        for day in days {
            let cityId = day.$city.id
            let sortedPOIs = day.pois.sorted { $0.sortOrder < $1.sortOrder }
            let pois = try sortedPOIs.map { try makePOIDTO($0.poi) }
            cityBlocks.append(
                RouteCityBlock(
                    cityId: cityId,
                    name: day.city.name,
                    stayHours: day.stayHours,
                    pois: pois
                )
            )
            dayDtos.append(DayPlanDTO(dayIndex: day.dayIndex, cityId: cityId, pois: pois))
        }

        let segments = try await RouteSegment.query(on: db)
            .filter(\.$route.$id == routeId)
            .all()
        let segmentDtos: [RouteSegmentDTO] = segments.map { seg in
            RouteSegmentDTO(
                fromCityId: seg.$fromCity.id,
                toCityId: seg.$toCity.id,
                distanceKm: seg.distanceKm,
                travelTimeMin: seg.travelTimeMin,
                transportMode: seg.transportMode
            )
        }

        let warnings = (route.summary.warnings ?? []).map { RouteWarningDTO(code: $0.code, message: $0.message) }
        return RouteBuildResponse(
            routeId: routeId,
            status: "done",
            totalScore: route.totalScore,
            coverage: route.summary.coverage ?? 0,
            explanation: route.summary.explanation ?? "",
            warnings: warnings,
            cities: cityBlocks,
            segments: segmentDtos,
            days: dayDtos
        )
    }

    private func makePOIDTO(_ p: POI) throws -> POIResponseDTO {
        guard let id = p.id else {
            throw APIError(.internalServerError, code: "poi", message: "POI id missing")
        }
        return POIResponseDTO(
            id: id,
            name: p.name,
            description: p.description,
            address: p.address,
            imageURL: p.imageURL,
            lat: p.lat,
            lon: p.lon,
            weight: p.weight,
            popularity: p.popularity,
            visitDurationMin: p.visitDurationMin,
            categories: p.categories.map(\.code)
        )
    }
}
