import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Обёртка для навигации к результату маршрута (Hashable по `routeId`).
private struct IdentifiedRoute: Hashable {
    let routeId: UUID
    let response: RouteBuildResponse

    init(_ response: RouteBuildResponse) {
        self.routeId = response.routeId
        self.response = response
    }

    static func == (lhs: IdentifiedRoute, rhs: IdentifiedRoute) -> Bool {
        lhs.routeId == rhs.routeId
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(routeId)
    }
}

struct MainPlannerShellView: View {
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            MainPlannerView(path: $path)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        // Ресурс `travel` — официальный SVG с fonts.gstatic (см. Assets/travel.imageset/SOURCE.txt)
                        Image("travel")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 24, height: 24)
                            .accessibilityLabel("Логотип")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            ProfileView()
                        } label: {
                            Image(systemName: "person.circle")
                        }
                        .accessibilityLabel("Профиль")
                    }
                }
                .onAppear {
                    #if canImport(UIKit)
                    assert(UIImage(named: "travel") != nil, "В каталоге должен быть набор `travel` (Material Symbols travel).")
                    #endif
                }	
                .navigationDestination(for: IdentifiedRoute.self) { item in
                    RouteResultGroupedView(response: item.response)
                }
        }
    }
}

struct MainPlannerView: View {
    @EnvironmentObject private var app: AppController
    @Binding var path: NavigationPath
    @StateObject private var plannerFeature = PlannerFeature()

    var body: some View {
        ZStack {
            Form {
                citySection
                categoriesSection
                tripSection
                transportSection
                preferencesSection
                errorSection
                composeSection
            }
            .navigationTitle("Планировщик")
            .navigationBarTitleDisplayMode(.large)

            if plannerFeature.building {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.4)
                    Text("Подбираем маршрут…").font(.headline)
                }
                .padding(28)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private var citySection: some View {
        Section("Город старта") {
            Picker("Город", selection: $plannerFeature.selectedCityName) {
                Text("Выберите город").tag(String?.none)
                ForEach(topRussianCities) { city in
                    Text(city.name).tag(Optional(city.name))
                }
            }
            .pickerStyle(.menu)
        }
    }

    private var categoriesSection: some View {
        Section("Интересы") {
            ForEach(routeCategoryCodes, id: \.code) { item in
                Toggle(isOn: Binding(
                    get: { plannerFeature.selectedCategories.contains(item.code) },
                    set: { on in
                        if on {
                            plannerFeature.selectedCategories.insert(item.code)
                        } else {
                            plannerFeature.selectedCategories.remove(item.code)
                        }
                    }
                )) {
                    Text(item.title)
                }
            }
        }
    }

    private var tripSection: some View {
        Section("Длительность") {
            Stepper("Дней: \(plannerFeature.tripDays)", value: $plannerFeature.tripDays, in: 1...30)
            Stepper(
                "Часов в пути в день: \(plannerFeature.maxDailyHours)",
                value: $plannerFeature.maxDailyHours,
                in: 1...20
            )
            Toggle("Кольцевой маршрут (возврат в город старта)", isOn: $plannerFeature.isRoundTrip)
        }
    }

    private var transportSection: some View {
        Section("Способы перемещения") {
            ForEach(TransportModeOption.allCases) { mode in
                Toggle(isOn: Binding(
                    get: { plannerFeature.transportModes.contains(mode) },
                    set: { on in
                        if on {
                            plannerFeature.transportModes.insert(mode)
                        } else {
                            plannerFeature.transportModes.remove(mode)
                        }
                    }
                )) {
                    Label(mode.title, systemImage: mode.systemImage)
                }
            }
        }
    }

    private var preferencesSection: some View {
        Section("Стиль и сезон") {
            Picker("Темп", selection: $plannerFeature.travelStyle) {
                ForEach(TravelStyleOption.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            Picker("Сезон", selection: $plannerFeature.season) {
                ForEach(SeasonOption.allCases) { season in
                    Text(season.title).tag(season)
                }
            }
        }
    }

    @ViewBuilder
    private var errorSection: some View {
        if let errorMessage = plannerFeature.errorMessage {
            Section {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
    }

    private var composeSection: some View {
        Section {
            Button {
                Task {
                    if let response = await plannerFeature.composeRoute(app: app) {
                        path.append(IdentifiedRoute(response))
                    }
                }
            } label: {
                Text("Составить маршрут")
            }
            .disabled(plannerFeature.isComposeDisabled)
        }
    }
}
