import SwiftUI

struct SavedRoutesView: View {
    @EnvironmentObject private var app: AppController
    @State private var routes: [RouteListItem] = []
    @State private var loading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if loading && routes.isEmpty {
                ProgressView("Загрузка маршрутов…")
            } else if let errorMessage {
                ContentUnavailableView("Ошибка загрузки", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else if routes.isEmpty {
                ContentUnavailableView("Маршрутов пока нет", systemImage: "map")
            } else {
                List(routes) { item in
                    NavigationLink {
                        SavedRouteDetailsView(routeId: item.routeId)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Маршрут на \(item.totalDays) дн.")
                        }
                    }
                }
            }
        }
        .navigationTitle("Сохраненные маршруты")
        .task { await load() }
    }

    private func load() async {
        if loading { return }
        loading = true
        defer { loading = false }
        do {
            routes = try await app.client.routes(status: nil, savedOnly: true, limit: 100, offset: 0)
        } catch {
            errorMessage = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct SavedRouteDetailsView: View {
    @EnvironmentObject private var app: AppController
    @Environment(\.dismiss) private var dismiss
    let routeId: UUID
    @State private var route: RouteBuildResponse?
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var showDeletedPopup = false

    var body: some View {
        Group {
            if let route {
                RouteResultGroupedView(response: route, canSaveRoute: false)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Удалить") {
                                Task { await unsave() }
                            }
                        }
                    }
            } else if loading {
                ProgressView("Загрузка маршрута…")
            } else if let errorMessage {
                ContentUnavailableView("Ошибка загрузки", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else {
                ContentUnavailableView("Маршрут недоступен", systemImage: "map")
            }
        }
        .task { await load() }
        .alert("Маршрут удален", isPresented: $showDeletedPopup) {
            Button("OK") { dismiss() }
        } message: {
            Text("Маршрут успешно удален из сохраненных.")
        }
    }

    private func load() async {
        if loading { return }
        loading = true
        defer { loading = false }
        do {
            route = try await app.client.route(id: routeId)
        } catch {
            errorMessage = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func unsave() async {
        do {
            try await app.client.unsaveRoute(id: routeId)
            showDeletedPopup = true
        } catch {
            errorMessage = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}
