import Foundation

// MARK: - Public domain types (snapshot inputs / outputs)

/// Версия алгоритма, которая попадает в `RouteSummaryJSON.algorithmVersion`
/// и в `RequestHash`. При изменении любых правил скоринга/обхода версия должна
/// меняться, чтобы старые кэши инвалидировались.
enum RouteAlgorithmVersion {
    static let current = "beam-v2"
}

/// Чистая логика планирования (без Fluent). Все геометрические запросы инкапсулированы
/// в `GeoDistanceCalculating`. Планировщик детерминирован: при одинаковом входе всегда
/// возвращает одинаковый результат, потому что используется стабильный порядок и
/// явные тай-брейкеры по `id`.
struct RoutePlanner: Sendable {
    var geo: any GeoDistanceCalculating
    var beamWidth: Int = 8
    var maxSearchSeconds: TimeInterval = 4
    /// Источник «текущего времени» (для дедлайна beam-search). Заменяется в тестах.
    var clock: @Sendable () -> Date = { Date() }

    init(
        geo: any GeoDistanceCalculating,
        beamWidth: Int = 8,
        maxSearchSeconds: TimeInterval = 4,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.geo = geo
        self.beamWidth = beamWidth
        self.maxSearchSeconds = maxSearchSeconds
        self.clock = clock
    }

    struct CitySnap: Sendable, Hashable {
        var id: Int64
        var name: String
        var lat: Double
        var lon: Double
        var transportHubScore: Double
        var avgStayHours: Int
    }

    struct EdgeSnap: Sendable {
        var from: Int64
        var to: Int64
        var distanceKm: Double
        var travelTimeMin: Int
        var modes: [TransportMode]
        var basePenalty: Double
    }

    struct POISnap: Sendable {
        var id: Int64
        var name: String
        var lat: Double
        var lon: Double
        var weight: Double
        var popularity: Double
        var visitDurationMin: Int
        var categoryCodes: [String]
        var seasonality: SeasonalityFactors?
    }

    struct SeasonalityFactors: Sendable, Hashable {
        var summer: Double?
        var autumn: Double?
        var winter: Double?
        var spring: Double?

        func multiplier(for season: Season) -> Double {
            switch season {
            case .summer: return summer ?? 1.0
            case .autumn: return autumn ?? 1.0
            case .winter: return winter ?? 1.0
            case .spring: return spring ?? 1.0
            }
        }
    }

    enum Season: String, Sendable {
        case summer, autumn, winter, spring

        static func parse(_ raw: String) -> Season {
            switch raw.lowercased() {
            case "winter": return .winter
            case "autumn", "fall": return .autumn
            case "spring": return .spring
            default: return .summer
            }
        }
    }

    enum TravelStyle: String, Sendable {
        case relaxed, balanced, intense

        static func parse(_ raw: String) -> TravelStyle {
            switch raw.lowercased() {
            case "relaxed": return .relaxed
            case "intense": return .intense
            default: return .balanced
            }
        }

        /// Доля от запаса часов в день, отводимая на посещения POI (после переезда).
        var visitBudgetFactor: Double {
            switch self {
            case .relaxed: return 0.55
            case .balanced: return 0.7
            case .intense: return 0.85
            }
        }

        /// Множитель скоринга города/POI.
        var scoreMultiplier: Double {
            switch self {
            case .relaxed: return 1.05
            case .balanced: return 1.0
            case .intense: return 0.95
            }
        }
    }

    struct PlanInput: Sendable {
        var origin: CitySnap
        var tripDays: Int
        var categoryCodes: Set<String>
        /// Разрешённый суммарный лимит переезда между городами в минутах за день.
        var maxDailyTravelMin: Int
        var transportModes: Set<TransportMode>
        var season: Season
        var travelStyle: TravelStyle
        var roundTrip: Bool
        var cities: [CitySnap]
        var edges: [EdgeSnap]
        var poisByCity: [Int64: [POISnap]]
    }

    struct SegmentLeg: Sendable {
        var from: Int64
        var to: Int64
        var distanceKm: Double
        var travelMin: Int
        var mode: TransportMode
    }

    struct DayAssignment: Sendable {
        var day: Int
        var cityId: Int64
        var pois: [POISnap]
    }

    struct PlannedRoute: Sendable {
        var cityIds: [Int64]
        var totalScore: Double
        var totalTravelMin: Int
        var segments: [SegmentLeg]
        var cityStayHours: [Int64: Int]
        var dayAssignments: [DayAssignment]
        var coverage: Double
        var warnings: [PlanWarning]
        var summary: String
        var algorithmVersion: String
    }

    /// Машинно-читаемый код предупреждения + локализованное сообщение.
    struct PlanWarning: Sendable, Hashable {
        var code: String
        var message: String
    }

    // MARK: - Public entry point

    func plan(_ input: PlanInput) -> PlannedRoute {
        let context = PlanContext(input: input, geo: geo, deadline: clock().addingTimeInterval(maxSearchSeconds))
        let chain = buildBestChain(context: context)
        let arrangement = scheduleDays(chain: chain, context: context)
        let segments = buildSegments(arrangement.cityIds, context: context)
        let totalTravel = segments.reduce(0) { $0 + $1.travelMin }
        let totalScore = computeTotalScore(arrangement.dayAssignments, segments: segments, context: context)
        let coverage = context.coverage
        let warnings = collectWarnings(
            chain: chain.cityIds,
            arrangement: arrangement,
            segments: segments,
            totalTravelMin: totalTravel,
            context: context
        )
        let summary = renderSummary(
            arrangement: arrangement,
            segments: segments,
            coverage: coverage,
            context: context
        )
        return PlannedRoute(
            cityIds: arrangement.cityIds,
            totalScore: totalScore,
            totalTravelMin: totalTravel,
            segments: segments,
            cityStayHours: arrangement.stayHours,
            dayAssignments: arrangement.dayAssignments,
            coverage: coverage,
            warnings: warnings,
            summary: summary,
            algorithmVersion: RouteAlgorithmVersion.current
        )
    }

    /// Подбор POI с явным `excluding`-аккумулятором и бюджетом времени дня.
    func pickPOIs(
        for cityId: Int64,
        in input: PlanInput,
        budgetMin: Int,
        excluding: Set<Int64> = []
    ) -> [POISnap] {
        let context = PlanContext(input: input, geo: geo, deadline: .distantFuture)
        return context.pickPOIs(for: cityId, budgetMin: budgetMin, excluding: excluding)
    }
}

// MARK: - Context (encapsulates all derived data shared across phases)

private struct PlanContext {
    let input: RoutePlanner.PlanInput
    let geo: any GeoDistanceCalculating
    let deadline: Date

    let cityById: [Int64: RoutePlanner.CitySnap]
    let realEdges: [RoutePlanner.EdgeSnap]
    let outgoingEdges: [Int64: [RoutePlanner.EdgeSnap]]
    let allowedModes: Set<TransportMode>

    /// Кэш скоров POI по `id` после применения сезонности и стиля.
    let poiScoreById: [Int64: Double]
    /// Кэш скора города на основе его POI: используется в beam-сортировке.
    private let cityThemeScoreCache: [Int64: Double]
    let coverage: Double

    let maxRadiusKm: Double
    let maxJumpKm: Double
    let visitBudgetMinPerDay: Int

    init(input: RoutePlanner.PlanInput, geo: any GeoDistanceCalculating, deadline: Date) {
        self.input = input
        self.geo = geo
        self.deadline = deadline

        self.cityById = Dictionary(uniqueKeysWithValues: input.cities.map { ($0.id, $0) })
        self.realEdges = input.edges
        var adj: [Int64: [RoutePlanner.EdgeSnap]] = [:]
        for e in input.edges { adj[e.from, default: []].append(e) }
        self.outgoingEdges = adj
        self.allowedModes = input.transportModes

        // Радиус и длина прыжка опираются на возможности выбранных режимов:
        // если разрешён plane — летим далеко, если только walk — почти никуда не идём.
        let modeMax = input.transportModes.map { TransportSpec.maxDistanceKm($0) }.max() ?? 0
        let baseRadius = 700 + Double(input.tripDays) * 800
        self.maxRadiusKm = min(12_000, max(baseRadius, modeMax * Double(input.tripDays)))
        let baseJump = 400 + Double(input.tripDays) * 150
        self.maxJumpKm = min(12_000, max(baseJump, modeMax))

        // Бюджет дня на посещение POI: max_daily_travel_hours включает только переезд.
        // Стандартный пользовательский день оцениваем как 10 часов активности.
        let defaultActiveDayMin = 10 * 60
        let visitBudget = Double(defaultActiveDayMin) * RoutePlanner.TravelStyle.balanced.visitBudgetFactor
        self.visitBudgetMinPerDay = Int(visitBudget * (input.travelStyle.visitBudgetFactor / RoutePlanner.TravelStyle.balanced.visitBudgetFactor))

        // 1) Скоры POI: weight*(1+popularity) * seasonality * stylefactor.
        var totalRelevant = 0
        var totalAll = 0
        var poiScore: [Int64: Double] = [:]
        for (_, list) in input.poisByCity {
            totalAll += list.count
            for p in list {
                guard !p.categoryCodes.isEmpty else { continue }
                let isRelevant = !Set(p.categoryCodes).isDisjoint(with: input.categoryCodes)
                if isRelevant { totalRelevant += 1 }
                let seasonMul = p.seasonality?.multiplier(for: input.season) ?? 1.0
                let base = max(0.05, p.weight) * (1 + max(0, p.popularity))
                poiScore[p.id] = base * seasonMul * input.travelStyle.scoreMultiplier
            }
        }
        self.poiScoreById = poiScore
        self.coverage = totalAll == 0 ? 0 : Double(totalRelevant) / Double(totalAll)

        // 2) Скор города: ∑(scoreOfRelevantPOI) с насыщением + diversity bonus.
        var cityCache: [Int64: Double] = [:]
        for city in input.cities {
            let list = input.poisByCity[city.id] ?? []
            let relevant = list.filter { !Set($0.categoryCodes).isDisjoint(with: input.categoryCodes) }
            if relevant.isEmpty {
                cityCache[city.id] = 0.05
                continue
            }
            // Сумма с логарифмическим насыщением: log2(1+n) даёт убывающую отдачу.
            let sum = relevant.reduce(0.0) { acc, p in acc + (poiScore[p.id] ?? 0) }
            let n = Double(relevant.count)
            let saturated = sum * (log2(1 + n) / max(1, n))
            let coveredCats = Set(relevant.flatMap(\.categoryCodes)).intersection(input.categoryCodes)
            let diversityBonus = 1.0 + min(0.5, Double(coveredCats.count) * 0.08)
            let hubBonus = 1.0 + (city.transportHubScore / 100.0) * 0.05
            cityCache[city.id] = saturated * diversityBonus * hubBonus
        }
        self.cityThemeScoreCache = cityCache
    }

    func cityThemeScore(_ id: Int64) -> Double {
        cityThemeScoreCache[id] ?? 0.05
    }

    func deadlineReached() -> Bool { Date() > deadline }

    /// Возвращает реальное ребро либо синтетическое (с подбором лучшего mode из allowedModes),
    /// если расстояние укладывается в ограничения.
    func edgeOrSynthetic(from: Int64, to: Int64) -> RoutePlanner.EdgeSnap? {
        if let existing = realEdges.first(where: { $0.from == from && $0.to == to }) {
            // Реальное ребро: фильтруем по allowedModes хотя бы по пересечению.
            if !Set(existing.modes).isDisjoint(with: allowedModes) {
                return existing
            }
            return nil
        }
        guard let a = cityById[from], let b = cityById[to] else { return nil }
        let d = geo.distanceKm(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
        guard d <= maxJumpKm, d <= maxRadiusKm else { return nil }
        // Подбираем лучший доступный режим.
        let candidates = allowedModes.compactMap { mode -> (mode: TransportMode, time: Int)? in
            guard let t = TransportSpec.travelTimeMinutes(mode: mode, distanceKm: d) else { return nil }
            return (mode, t)
        }
        guard let best = candidates.min(by: { $0.time < $1.time }) else { return nil }
        let penalty = max(0, (d - 200) * 0.015)
        return RoutePlanner.EdgeSnap(
            from: from,
            to: to,
            distanceKm: d,
            travelTimeMin: best.time,
            modes: [best.mode],
            basePenalty: penalty
        )
    }

    /// Подбор лучшего разрешённого режима для существующего ребра.
    func pickMode(_ edge: RoutePlanner.EdgeSnap) -> TransportMode {
        let edgeModes = Set(edge.modes)
        // Среди разрешённых пользователем — берём минимальное время по физической формуле.
        let candidates = edgeModes.intersection(allowedModes)
            .compactMap { mode -> (TransportMode, Int)? in
                if let actual = TransportSpec.travelTimeMinutes(mode: mode, distanceKm: edge.distanceKm) {
                    return (mode, actual)
                }
                return nil
            }
        if let pick = candidates.min(by: { $0.1 < $1.1 }) {
            return pick.0
        }
        // Фолбэк: первый доступный mode у ребра (сохраняем детерминизм через сортировку).
        return edgeModes.sorted(by: { $0.rawValue < $1.rawValue }).first ?? .car
    }

    /// Подбор POI на день: сортировка по убыванию скора, диверсификация категорий,
    /// исключение уже использованных, остановка при исчерпании бюджета времени.
    func pickPOIs(for cityId: Int64, budgetMin: Int, excluding: Set<Int64>) -> [RoutePlanner.POISnap] {
        let list = (input.poisByCity[cityId] ?? []).filter { !excluding.contains($0.id) }
        let relevant = list.filter { !Set($0.categoryCodes).isDisjoint(with: input.categoryCodes) }
        let pool = relevant.isEmpty ? list : relevant

        // Стабильная сортировка: score desc, id asc.
        let sorted = pool.sorted { a, b in
            let sa = poiScoreById[a.id] ?? 0
            let sb = poiScoreById[b.id] ?? 0
            if sa != sb { return sa > sb }
            return a.id < b.id
        }

        var picked: [RoutePlanner.POISnap] = []
        var seenCats: Set<String> = []
        var spent = 0
        for p in sorted {
            // Останавливаемся, когда вышли за бюджет дня (с запасом 10%).
            let needed = max(30, p.visitDurationMin)
            if spent + needed > Int(Double(budgetMin) * 1.1), picked.count >= 2 { break }

            let pCats = Set(p.categoryCodes).intersection(input.categoryCodes)
            let isPureDup = !pCats.isEmpty && pCats.isSubset(of: seenCats)
            if isPureDup, picked.count >= 3 { continue }

            picked.append(p)
            seenCats.formUnion(p.categoryCodes)
            spent += needed
            if picked.count >= 6 { break }
        }
        return picked
    }
}

// MARK: - Beam search (chain selection)

private struct BeamState: Sendable {
    var chain: [Int64]
    var travelMin: Int
    var score: Double
}

private struct ChainResult {
    var cityIds: [Int64]
    var travelMin: Int
}

extension RoutePlanner {
    fileprivate func buildBestChain(context: PlanContext) -> ChainResult {
        // Сценарий 1: 1 день — берём только origin.
        let needCities = max(1, context.input.tripDays)
        let extraJumps = max(0, needCities - 1)
        if extraJumps == 0 {
            return ChainResult(cityIds: [context.input.origin.id], travelMin: 0)
        }

        // Сценарий round-trip: ищем цепочку длиной (needCities - 1) промежуточных городов,
        // потом возвращение в origin фиксируется уже в scheduleDays. В beam считаем стоимость
        // обратного ребра в финальном tie-break.
        let chainLength = context.input.roundTrip ? max(1, needCities - 1) : needCities

        let initialScore = scoreChain([context.input.origin.id], context: context)
        var beam: [BeamState] = [
            BeamState(chain: [context.input.origin.id], travelMin: 0, score: initialScore),
        ]
        var bestComplete: BeamState?

        let stepsToTake = max(0, chainLength - 1)
        for _ in 0..<stepsToTake {
            if context.deadlineReached() { break }
            var nextStates: [BeamState] = []
            for state in beam {
                guard let last = state.chain.last else { continue }
                let visited = Set(state.chain)

                // Стабильно собираем кандидатов: реальные исходящие, потом синтетические.
                var candidateIds: [Int64] = []
                var seen = Set<Int64>()
                if let outs = context.outgoingEdges[last] {
                    let sortedOuts = outs.sorted { $0.to < $1.to }
                    for edge in sortedOuts where !visited.contains(edge.to) {
                        if seen.insert(edge.to).inserted { candidateIds.append(edge.to) }
                    }
                }
                let sortedCities = context.input.cities.sorted { $0.id < $1.id }
                for city in sortedCities where !visited.contains(city.id) && city.id != last {
                    if seen.contains(city.id) { continue }
                    if context.edgeOrSynthetic(from: last, to: city.id) != nil {
                        seen.insert(city.id)
                        candidateIds.append(city.id)
                    }
                }

                for nextId in candidateIds {
                    guard let edge = context.edgeOrSynthetic(from: last, to: nextId) else { continue }
                    if edge.travelTimeMin > context.input.maxDailyTravelMin { continue }
                    let totalTravel = state.travelMin + edge.travelTimeMin
                    if totalTravel > context.input.maxDailyTravelMin * context.input.tripDays { continue }

                    var newChain = state.chain
                    newChain.append(nextId)
                    let chainScore = scoreChain(newChain, context: context)
                    nextStates.append(
                        BeamState(chain: newChain, travelMin: totalTravel, score: chainScore)
                    )
                }
            }
            if nextStates.isEmpty { break }
            // Стабильная сортировка: score desc, travelMin asc, lastCity asc.
            nextStates.sort { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                if lhs.travelMin != rhs.travelMin { return lhs.travelMin < rhs.travelMin }
                return (lhs.chain.last ?? 0) < (rhs.chain.last ?? 0)
            }
            beam = Array(nextStates.prefix(beamWidth))
            if let top = beam.first, top.chain.count == chainLength {
                if let cur = bestComplete {
                    if top.score > cur.score { bestComplete = top }
                } else {
                    bestComplete = top
                }
            }
        }

        // Если полную цепь не удалось собрать — берём лучшего из beam.
        let finalState = bestComplete ?? beam.max { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            return lhs.chain.count < rhs.chain.count
        } ?? BeamState(chain: [context.input.origin.id], travelMin: 0, score: initialScore)
        return ChainResult(cityIds: finalState.chain, travelMin: finalState.travelMin)
    }

    fileprivate func scoreChain(_ chain: [Int64], context: PlanContext) -> Double {
        guard !chain.isEmpty else { return 0 }
        let cityScore = chain.reduce(0.0) { $0 + context.cityThemeScore($1) }
        if chain.count < 2 { return cityScore }
        var transport = 0.0
        for i in 0..<(chain.count - 1) {
            guard let edge = context.edgeOrSynthetic(from: chain[i], to: chain[i + 1]) else { return -Double.infinity }
            let hub = (context.cityById[edge.to]?.transportHubScore ?? 0) / 100
            let travelH = Double(edge.travelTimeMin) / 60
            transport += hub * 0.2 - travelH * 0.18 - edge.basePenalty * 0.01 - edge.distanceKm * 0.0005
        }
        return cityScore + transport
    }
}

// MARK: - Day arrangement (chain → days, POIs, stay hours)

private struct ArrangedRoute {
    var cityIds: [Int64]
    var stayHours: [Int64: Int]
    var dayAssignments: [RoutePlanner.DayAssignment]
}

extension RoutePlanner {
    fileprivate func scheduleDays(chain: ChainResult, context: PlanContext) -> ArrangedRoute {
        var cityIds = chain.cityIds
        let needDays = max(1, context.input.tripDays)
        // 1) Расширение / усечение под нужное число дней.
        if cityIds.count < needDays {
            // Если round-trip и цепочка короче — добиваем повтором последнего города.
            // На последнем дне всё равно поставим origin при round-trip.
            while cityIds.count < needDays {
                cityIds.append(cityIds.last ?? context.input.origin.id)
            }
        } else if cityIds.count > needDays {
            cityIds = Array(cityIds.prefix(needDays))
        }
        // 2) Round-trip: гарантируем, что последний день — origin.
        if context.input.roundTrip, needDays > 1 {
            cityIds[cityIds.count - 1] = context.input.origin.id
        }

        // 3) Распределение POI по дням с накоплением `usedPoiIds`.
        var stayMap: [Int64: Int] = [:]
        var dayAssignments: [DayAssignment] = []
        var usedPoi = Set<Int64>()
        let visitBudget = context.visitBudgetMinPerDay

        for (idx, cid) in cityIds.enumerated() {
            let pois = context.pickPOIs(for: cid, budgetMin: visitBudget, excluding: usedPoi)
            for p in pois { usedPoi.insert(p.id) }
            let avg = context.cityById[cid]?.avgStayHours ?? 8
            stayMap[cid] = min(14, max(4, avg))
            dayAssignments.append(DayAssignment(day: idx + 1, cityId: cid, pois: pois))
        }

        return ArrangedRoute(cityIds: cityIds, stayHours: stayMap, dayAssignments: dayAssignments)
    }

    fileprivate func buildSegments(_ cityIds: [Int64], context: PlanContext) -> [SegmentLeg] {
        guard cityIds.count > 1 else { return [] }
        var segs: [SegmentLeg] = []
        for i in 0..<(cityIds.count - 1) {
            let from = cityIds[i]
            let to = cityIds[i + 1]
            if from == to { continue }
            guard let edge = context.edgeOrSynthetic(from: from, to: to) else { continue }
            let mode = context.pickMode(edge)
            let actualTime = TransportSpec.travelTimeMinutes(mode: mode, distanceKm: edge.distanceKm) ?? edge.travelTimeMin
            segs.append(
                SegmentLeg(
                    from: from,
                    to: to,
                    distanceKm: edge.distanceKm,
                    travelMin: actualTime,
                    mode: mode
                )
            )
        }
        return segs
    }

    fileprivate func computeTotalScore(
        _ days: [DayAssignment],
        segments: [SegmentLeg],
        context: PlanContext
    ) -> Double {
        let poiScores = days.flatMap(\.pois).map { context.poiScoreById[$0.id] ?? 0 }.reduce(0, +)
        let segmentPenalty = segments.reduce(0.0) { $0 + Double($1.travelMin) / 600.0 }
        let raw = poiScores - segmentPenalty
        // Нормализация в [0..1]: эмпирическая шкала, мягкая логистика.
        let normalized = 1.0 - exp(-max(0, raw) / 4.0)
        return min(1, max(0, normalized))
    }

    fileprivate func collectWarnings(
        chain: [Int64],
        arrangement: ArrangedRoute,
        segments: [SegmentLeg],
        totalTravelMin: Int,
        context: PlanContext
    ) -> [PlanWarning] {
        var warnings: [PlanWarning] = []
        if context.coverage <= 0.0001 {
            warnings.append(.init(
                code: "no_category_match",
                message: "Не нашли точек по выбранным интересам — показан общий маршрут."
            ))
        } else if context.coverage < 0.05 {
            warnings.append(.init(
                code: "low_coverage",
                message: "Точек по выбранным интересам мало; некоторые дни могут быть неполными."
            ))
        }
        if context.input.tripDays > 1, arrangement.cityIds.allSatisfy({ $0 == context.input.origin.id }) {
            warnings.append(.init(
                code: "single_city_fallback",
                message: "Не удалось добавить другие города — маршрут проходит только в городе старта."
            ))
        }
        let uniqueCities = Set(arrangement.cityIds).count
        if context.input.tripDays > 1, uniqueCities == 1 {
            warnings.append(.init(
                code: "city_repeated",
                message: "Все дни проходят в одном городе — POI распределены без повторов."
            ))
        }
        if totalTravelMin > context.input.maxDailyTravelMin * context.input.tripDays {
            warnings.append(.init(
                code: "travel_budget_exceeded",
                message: "Суммарное время в пути превышает дневной лимит."
            ))
        }
        if context.input.roundTrip,
           let first = arrangement.cityIds.first,
           let last = arrangement.cityIds.last,
           first != last
        {
            warnings.append(.init(
                code: "round_trip_broken",
                message: "Не удалось завершить маршрут в городе старта — проверьте режимы транспорта."
            ))
        }
        let activeDayPOI = arrangement.dayAssignments.contains { !$0.pois.isEmpty }
        if !activeDayPOI {
            warnings.append(.init(
                code: "empty_pois",
                message: "В выбранных городах нет точек интереса по этим параметрам."
            ))
        }
        return warnings
    }

    fileprivate func renderSummary(
        arrangement: ArrangedRoute,
        segments: [SegmentLeg],
        coverage: Double,
        context: PlanContext
    ) -> String {
        let cityNames = arrangement.cityIds.compactMap { context.cityById[$0]?.name }
        let uniqueOrdered = orderedUnique(cityNames)
        let coveragePct = Int(coverage * 100)
        let modes = Set(segments.map(\.mode)).map(\.displayName).sorted().joined(separator: ", ")
        var parts: [String] = []
        parts.append("Маршрут на \(context.input.tripDays) дн., города: \(uniqueOrdered.joined(separator: " → "))")
        if !modes.isEmpty {
            parts.append("транспорт: \(modes)")
        }
        parts.append("покрытие интересов: \(coveragePct)%")
        return parts.joined(separator: "; ")
    }

    private func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for v in values where seen.insert(v).inserted { result.append(v) }
        return result
    }
}
