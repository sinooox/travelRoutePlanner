import Fluent
import Foundation
import Vapor

/// Оркестратор построения маршрутов. Отвечает только за порядок шагов:
/// нормализация → advisory lock → проверка кэша → сборка снапшота →
/// планирование (off the event-loop) → сохранение → формирование ответа.
struct RouteBuildService: Sendable {
    let geo: any GeoDistanceCalculating
    let assembler: RoutePlanInputAssembler
    let cache: RouteCacheRepository
    let persister: RoutePersister
    let response: RouteResponseAssembler
    let planner: RoutePlanner

    init(
        geo: any GeoDistanceCalculating = HaversineGeoDistance(),
        planner: RoutePlanner? = nil
    ) {
        self.geo = geo
        self.planner = planner ?? RoutePlanner(geo: geo)
        self.assembler = RoutePlanInputAssembler(geo: geo)
        self.cache = RouteCacheRepository()
        self.persister = RoutePersister()
        self.response = RouteResponseAssembler()
    }

    // MARK: - Build

    func build(
        body: RouteBuildRequest,
        user: User,
        on db: any Database,
        logger: Logger
    ) async throws -> RouteBuildResponse {
        let normalized = try body.validateAndNormalize()
        guard let userId = user.id else {
            throw APIError(.unauthorized, code: "user", message: "Missing user")
        }

        let started = Date()
        logger.info(
            "route_build_started",
            metadata: [
                "user_id": .string(userId.uuidString),
                "origin_city_id": .stringConvertible(normalized.originCityId),
                "trip_days": .stringConvertible(normalized.tripDays),
                "modes": .string(normalized.transportModes.map(\.rawValue).sorted().joined(separator: ",")),
                "force_rebuild": .stringConvertible(normalized.forceRebuild),
            ]
        )

        let result = try await db.transaction { tdb -> UUID in
            // Atomic защита от гонок: блокируем (user, hash) на время транзакции.
            try await cache.acquireAdvisoryLock(userId: userId, requestHash: normalized.requestHash, on: tdb)

            // Кэш + force_rebuild
            if let (existingReq, existingRoute) = try await cache.findCached(
                userId: userId, requestHash: normalized.requestHash, on: tdb
            ) {
                if normalized.forceRebuild {
                    try await existingRoute.delete(on: tdb)
                    try await existingReq.delete(on: tdb)
                } else if let id = existingRoute.id {
                    return id
                }
            }

            // Сборка входа алгоритма из БД.
            let input = try await assembler.assemble(normalized: normalized, on: tdb)

            // CPU-heavy: считаем вне event-loop, но всё ещё в текущем async-контексте.
            let plan = await runPlannerOffEventLoop(input: input)

            // Сохраняем в той же транзакции, в которой держим advisory lock.
            return try await persister.persist(
                normalized: normalized,
                userId: userId,
                plan: plan,
                on: tdb
            )
        }

        let duration = Int(Date().timeIntervalSince(started) * 1000)
        logger.info(
            "route_build_finished",
            metadata: [
                "user_id": .string(userId.uuidString),
                "route_id": .string(result.uuidString),
                "duration_ms": .stringConvertible(duration),
            ]
        )
        return try await response.assemble(routeId: result, on: db)
    }

    // MARK: - Read

    func get(routeId: UUID, user: User, on db: any Database) async throws -> RouteBuildResponse {
        guard let userId = user.id else {
            throw APIError(.unauthorized, code: "user", message: "Missing user")
        }
        guard let route = try await Route.find(routeId, on: db) else {
            throw APIError(.notFound, code: "route", message: "Route not found")
        }
        if route.$user.id != userId {
            throw APIError(.forbidden, code: "route", message: "Forbidden")
        }
        return try await response.assemble(routeId: routeId, on: db)
    }

    func list(query: RouteListQuery, user: User, on db: any Database) async throws -> [RouteListItem] {
        guard let userId = user.id else {
            throw APIError(.unauthorized, code: "user", message: "Missing user")
        }
        let limit = min(max(query.limit ?? 20, 1), 100)
        let offset = max(query.offset ?? 0, 0)

        if let status = query.status, !status.isEmpty {
            let reqs = try await RouteRequest.query(on: db)
                .filter(\.$user.$id == userId)
                .filter(\.$status == status)
                .sort(\.$createdAt, .descending)
                .offset(offset)
                .limit(limit)
                .with(\.$builtRoute)
                .all()
            return reqs.compactMap { req in
                guard let route = req.builtRoute, let routeId = route.id, let requestId = req.id else { return nil }
                return RouteListItem(
                    routeId: routeId,
                    requestId: requestId,
                    totalScore: route.totalScore,
                    totalDays: route.totalDays,
                    status: req.status,
                    isSaved: route.isSaved
                )
            }
        }
        var rowsQuery = Route.query(on: db)
            .filter(\.$user.$id == userId)
            .with(\.$request)
            .sort(\.$createdAt, .descending)
        if let saved = query.saved {
            rowsQuery = rowsQuery.filter(\.$isSaved == saved)
        }
        let rows = try await rowsQuery.offset(offset).limit(limit).all()
        return try rows.map { route in
            guard let id = route.id else {
                throw APIError(.internalServerError, code: "route", message: "Route id missing")
            }
            return RouteListItem(
                routeId: id,
                requestId: route.$request.id,
                totalScore: route.totalScore,
                totalDays: route.totalDays,
                status: route.request.status,
                isSaved: route.isSaved
            )
        }
    }

    func setSaved(routeId: UUID, isSaved: Bool, user: User, on db: any Database) async throws {
        guard let userId = user.id else {
            throw APIError(.unauthorized, code: "user", message: "Missing user")
        }
        guard let route = try await Route.find(routeId, on: db) else {
            throw APIError(.notFound, code: "route", message: "Route not found")
        }
        guard route.$user.id == userId else {
            throw APIError(.forbidden, code: "route", message: "Forbidden")
        }
        route.isSaved = isSaved
        try await route.save(on: db)
    }

    func rebuild(
        routeId: UUID,
        body: RouteRebuildRequest,
        user: User,
        on db: any Database,
        logger: Logger
    ) async throws -> RouteBuildResponse {
        guard let userId = user.id else {
            throw APIError(.unauthorized, code: "user", message: "Missing user")
        }
        guard let route = try await Route.find(routeId, on: db) else {
            throw APIError(.notFound, code: "route", message: "Route not found")
        }
        if route.$user.id != userId {
            throw APIError(.forbidden, code: "route", message: "Forbidden")
        }
        let request = try await route.$request.get(on: db)
        let merged = RouteBuildRequest(
            originCityId: body.originCityId ?? request.$originCity.id,
            categories: body.categories ?? request.categories,
            tripDays: body.tripDays ?? request.tripDays,
            maxDailyTravelHours: body.maxDailyTravelHours ?? request.maxDailyTravelHours,
            transportModes: body.transportModes ?? request.transportModes,
            season: body.season ?? request.season,
            travelStyle: body.travelStyle ?? request.travelStyle,
            forceRebuild: true,
            isRoundTrip: body.isRoundTrip ?? request.isRoundTrip
        )
        return try await build(body: merged, user: user, on: db, logger: logger)
    }

    // MARK: - Helpers

    private func runPlannerOffEventLoop(
        input: RoutePlanner.PlanInput
    ) async -> RoutePlanner.PlannedRoute {
        // Снимаем планирование с event-loop, чтобы тяжёлый CPU не блокировал NIO.
        let p = self.planner
        return await Task.detached(priority: .userInitiated) {
            p.plan(input)
        }.value
    }
}
