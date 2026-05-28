import SwiftUI

struct AdminPanelView: View {
    var body: some View {
        Form {
            Section("Разделы") {
                NavigationLink("Управление пользователями") {
                    AdminUsersManagementView()
                }
                NavigationLink("Управление городами") {
                    AdminCitiesManagementView()
                }
                NavigationLink("Управление достопримечательностями") {
                    AdminAttractionsManagementView()
                }
            }
        }
        .navigationTitle("Админ-панель")
    }
}

private struct AdminUsersManagementView: View {
    @EnvironmentObject private var app: AppController
    @State private var users: [UserProfile] = []
    @State private var loading = false
    @State private var message: String?

    var body: some View {
        Form {
            if let message { Text(message).foregroundStyle(.secondary) }
            if loading && users.isEmpty {
                ProgressView("Загрузка пользователей…")
            } else {
                Section("Пользователи") {
                    ForEach(users) { user in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(user.fullName)
                                Text(user.email).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(user.role == "admin" ? "Сделать user" : "Сделать admin") {
                                Task { await toggleRole(for: user) }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Управление пользователями")
        .task { await loadUsers() }
    }

    private func loadUsers() async {
        if loading { return }
        loading = true
        defer { loading = false }
        do {
            users = try await app.client.adminUsers()
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleRole(for user: UserProfile) async {
        do {
            _ = try await app.client.adminUpdateUserRole(
                userId: user.id,
                role: user.role.lowercased() == "admin" ? "user" : "admin"
            )
            await loadUsers()
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct AdminCitiesManagementView: View {
    @EnvironmentObject private var app: AppController
    @State private var cityName = ""
    @State private var cityRegion = ""
    @State private var message: String?

    var body: some View {
        Form {
            if let message { Text(message).foregroundStyle(.secondary) }
            Section("Создать город") {
                TextField("Название", text: $cityName)
                TextField("Регион", text: $cityRegion)
                Button("Создать") { Task { await createCity() } }
            }
        }
        .navigationTitle("Управление городами")
    }

    private func createCity() async {
        guard !cityName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            _ = try await app.client.adminCreateCity(
                .init(
                    name: cityName.trimmingCharacters(in: .whitespaces),
                    country: "Russia",
                    region: cityRegion.isEmpty ? nil : cityRegion,
                    lat: 55.0,
                    lon: 37.0,
                    population: nil,
                    transportHubScore: 40,
                    avgStayHours: 6
                )
            )
            cityName = ""
            cityRegion = ""
            message = "Город создан"
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct AdminAttractionsManagementView: View {
    var body: some View {
        Form {
            Section("Действие") {
                NavigationLink("Создание") {
                    AdminCreateAttractionView()
                }
                NavigationLink("Редактирование") {
                    AdminEditAttractionView()
                }
            }
        }
        .navigationTitle("Управление достопримечательностями")
    }
}

private struct AdminCreateAttractionView: View {
    @EnvironmentObject private var app: AppController
    @State private var cities: [CitySummary] = []
    @State private var loading = false
    @State private var message: String?
    @State private var poiName = ""
    @State private var poiDescription = ""
    @State private var poiAddress = ""
    @State private var poiImageURL = ""
    @State private var poiCityId: Int64?
    @State private var poiCategories = Set<String>()

    var body: some View {
        Form {
            if let message { Text(message).foregroundStyle(.secondary) }
            Section("Создать достопримечательность") {
                Picker("Город", selection: $poiCityId) {
                    Text("Выберите город").tag(Int64?.none)
                    ForEach(cities) { city in
                        Text(city.name).tag(Optional(city.id))
                    }
                }
                TextField("Название", text: $poiName)
                TextField("Описание", text: $poiDescription)
                TextField("Адрес", text: $poiAddress)
                TextField("URL картинки", text: $poiImageURL)
                ForEach(routeCategoryCodes, id: \.code) { category in
                    Toggle(category.title, isOn: Binding(
                        get: { poiCategories.contains(category.code) },
                        set: { isOn in
                            if isOn {
                                poiCategories.insert(category.code)
                            } else {
                                poiCategories.remove(category.code)
                            }
                        }
                    ))
                }
                Button("Создать POI") { Task { await createPOI() } }
                    .disabled(loading)
            }
        }
        .navigationTitle("Создание")
        .task { await loadCities() }
    }

    private func loadCities() async {
        if loading { return }
        loading = true
        defer { loading = false }
        do {
            cities = try await app.client.cities(q: nil, country: "Russia", region: nil, limit: 500, offset: 0).items
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func createPOI() async {
        guard let cityId = poiCityId, !poiName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            _ = try await app.client.adminCreatePOI(
                .init(
                    cityId: cityId,
                    name: poiName.trimmingCharacters(in: .whitespaces),
                    description: poiDescription.isEmpty ? nil : poiDescription,
                    address: poiAddress.isEmpty ? nil : poiAddress,
                    imageURL: poiImageURL.isEmpty ? nil : poiImageURL,
                    lat: 55.0,
                    lon: 37.0,
                    weight: 1.0,
                    popularity: 0.7,
                    visitDurationMin: 90,
                    categories: Array(poiCategories)
                )
            )
            poiName = ""
            poiDescription = ""
            poiAddress = ""
            poiImageURL = ""
            poiCategories = []
            message = "Точка создана"
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct AdminEditAttractionView: View {
    @EnvironmentObject private var app: AppController
    @State private var message: String?
    @State private var editPoiId = ""
    @State private var editPoiName = ""
    @State private var editPoiDescription = ""
    @State private var editPoiAddress = ""
    @State private var editPoiImageURL = ""
    @State private var editPoiCategories = Set<String>()

    var body: some View {
        Form {
            if let message { Text(message).foregroundStyle(.secondary) }
            Section("Редактировать достопримечательность") {
                TextField("ID точки", text: $editPoiId)
                    .keyboardType(.numberPad)
                TextField("Новое название", text: $editPoiName)
                TextField("Новое описание", text: $editPoiDescription)
                TextField("Новый адрес", text: $editPoiAddress)
                TextField("Новый URL картинки", text: $editPoiImageURL)
                ForEach(routeCategoryCodes, id: \.code) { category in
                    Toggle(category.title, isOn: Binding(
                        get: { editPoiCategories.contains(category.code) },
                        set: { isOn in
                            if isOn {
                                editPoiCategories.insert(category.code)
                            } else {
                                editPoiCategories.remove(category.code)
                            }
                        }
                    ))
                }
                Button("Сохранить изменения") { Task { await updatePOI() } }
            }
        }
        .navigationTitle("Редактирование")
    }

    private func updatePOI() async {
        guard let poiId = Int64(editPoiId) else { return }
        do {
            _ = try await app.client.adminUpdatePOI(
                id: poiId,
                .init(
                    name: editPoiName.isEmpty ? nil : editPoiName,
                    description: editPoiDescription.isEmpty ? nil : editPoiDescription,
                    address: editPoiAddress.isEmpty ? nil : editPoiAddress,
                    imageURL: editPoiImageURL.isEmpty ? nil : editPoiImageURL,
                    categories: editPoiCategories.isEmpty ? nil : Array(editPoiCategories)
                )
            )
            editPoiName = ""
            editPoiDescription = ""
            editPoiAddress = ""
            editPoiImageURL = ""
            editPoiCategories = []
            message = "Точка обновлена"
        } catch {
            message = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }
}
