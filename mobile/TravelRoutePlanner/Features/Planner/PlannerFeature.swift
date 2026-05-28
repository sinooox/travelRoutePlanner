import Foundation

@MainActor
final class PlannerFeature: ObservableObject {
    @Published var selectedCityName: String?
    @Published var selectedCategories: Set<String> = []
    @Published var tripDays = 3
    @Published var maxDailyHours = 8
    @Published var isRoundTrip = false
    @Published var transportModes: Set<TransportModeOption> = [.train, .car]
    @Published var travelStyle: TravelStyleOption = .balanced
    @Published var season: SeasonOption = .current()
    @Published var building = false
    @Published var errorMessage: String?

    var isComposeDisabled: Bool {
        building
            || selectedCityName == nil
            || selectedCategories.isEmpty
            || transportModes.isEmpty
    }

    func composeRoute(app: AppController) async -> RouteBuildResponse? {
        errorMessage = nil
        building = true
        defer { building = false }

        guard let selectedCityName else {
            errorMessage = "Выберите город старта."
            return nil
        }
        guard !selectedCategories.isEmpty else {
            errorMessage = "Выберите хотя бы одну категорию интересов."
            return nil
        }
        guard !transportModes.isEmpty else {
            errorMessage = "Выберите хотя бы один способ перемещения."
            return nil
        }

        do {
            let cityId = try await resolveCityId(for: selectedCityName, app: app)
            let body = RouteBuildRequest(
                originCityId: cityId,
                categories: Array(selectedCategories).sorted(),
                tripDays: tripDays,
                maxDailyTravelHours: maxDailyHours,
                transportModes: transportModes.map(\.rawValue).sorted(),
                season: season.rawValue,
                travelStyle: travelStyle.rawValue,
                isRoundTrip: isRoundTrip,
                forceRebuild: false
            )
            return try await app.client.buildRoute(body)
        } catch let error as APIClientError {
            errorMessage = humanReadable(error)
            return nil
        } catch let error as PlannerLocalError {
            errorMessage = error.message
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Helpers

    private func resolveCityId(for cityName: String, app: AppController) async throws -> Int64 {
        let page = try await app.client.cities(q: cityName, country: "Russia", region: nil, limit: 5, offset: 0)
        // Точное совпадение по имени важнее, чем `contains`.
        if let exact = page.items.first(where: { $0.name.lowercased() == cityName.lowercased() }) {
            return exact.id
        }
        if let first = page.items.first {
            return first.id
        }
        throw PlannerLocalError(message: "Город \"\(cityName)\" пока недоступен для построения маршрута.")
    }

    private func humanReadable(_ error: APIClientError) -> String {
        switch error {
        case let .httpStatus(code, body):
            if let body {
                switch body.code {
                case "route_transport":
                    return "Выбранные способы передвижения не позволяют выехать из города старта. Измените транспорт или продолжительность."
                case "validation":
                    return body.message
                case "city":
                    return "Город не найден."
                default:
                    return "[\(code)] \(body.message)"
                }
            }
            return "Ошибка сервера (\(code))."
        case .transport:
            return "Нет соединения. Проверьте интернет и повторите."
        case .sessionEnded:
            return "Сессия истекла. Войдите заново."
        case .missingRefreshToken:
            return "Сессия истекла. Войдите заново."
        case .decoding:
            return "Не удалось разобрать ответ сервера."
        case .invalidURL, .noData:
            return "Сетевая ошибка."
        }
    }
}

/// Локальные ошибки, которые знает только клиент (нет на сервере).
struct PlannerLocalError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
