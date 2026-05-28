import SwiftUI

// MARK: - Auth flow (login first → register)

enum AuthDestination: Hashable {
    case register
}

struct AuthFlowRootView: View {
    @State private var path: [AuthDestination] = []
    @State private var sharedEmail = ""
    @State private var postRegisterBanner: String?

    var body: some View {
        NavigationStack(path: $path) {
            LoginView(
                email: $sharedEmail,
                banner: $postRegisterBanner,
                onRegisterTap: { path.append(.register) }
            )
            .navigationDestination(for: AuthDestination.self) { dest in
                switch dest {
                case .register:
                    RegisterView(email: $sharedEmail, banner: $postRegisterBanner, popToLogin: {
                        path = []
                    })
                }
            }
        }
    }
}

struct LoginView: View {
    @EnvironmentObject private var app: AppController
    @Binding var email: String
    @Binding var banner: String?
    var onRegisterTap: () -> Void

    @State private var password = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            if let banner, !banner.isEmpty {
                Section {
                    Text(banner)
                        .font(.subheadline)
                        .foregroundStyle(.green)
                }
            }
            Section("Вход") {
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                SecureField("Пароль", text: $password)
                    .textContentType(.password)
            }
            if let message {
                Section {
                    Text(message).foregroundStyle(.red)
                }
            }
            Section {
                Button {
                    Task { await submit() }
                } label: {
                    if busy { ProgressView() } else { Text("Войти") }
                }
                .disabled(busy || email.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
            }
            Section {
                Button("Нет аккаунта? Зарегистрироваться") {
                    message = nil
                    onRegisterTap()
                }
                .foregroundStyle(.tint)
            }
        }
        .navigationTitle("Вход")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: email) { _, _ in
            if banner != nil { banner = nil }
        }
    }

    private func submit() async {
        busy = true
        message = nil
        banner = nil
        defer { busy = false }
        do {
            _ = try await app.client.login(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password
            )
            app.markAuthenticated()
        } catch let err as APIClientError {
            message = err.errorDescription
        } catch {
            message = error.localizedDescription
        }
    }
}

struct RegisterView: View {
    @EnvironmentObject private var app: AppController
    @Binding var email: String
    @Binding var banner: String?
    var popToLogin: () -> Void

    @State private var password = ""
    @State private var fullName = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            Section("Новый аккаунт") {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                SecureField("Пароль (не менее 8 символов)", text: $password)
                    .textContentType(.newPassword)
                TextField("Имя и фамилия", text: $fullName)
                    .textContentType(.name)
            }
            if let message {
                Section { Text(message).foregroundStyle(.red) }
            }
            Section {
                Button {
                    Task { await submit() }
                } label: {
                    if busy { ProgressView() } else { Text("Зарегистрироваться") }
                }
                .disabled(
                    busy || email.trimmingCharacters(in: .whitespaces).isEmpty || password.count < 8
                        || fullName.trimmingCharacters(in: .whitespaces).isEmpty
                )
            }
        }
        .navigationTitle("Регистрация")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    message = nil
                    popToLogin()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Назад к входу")
            }
        }
    }

    private func submit() async {
        busy = true
        message = nil
        defer { busy = false }
        do {
            _ = try await app.client.register(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password,
                fullName: fullName.trimmingCharacters(in: .whitespaces),
                persistTokens: false
            )
            banner = "Аккаунт создан. Войдите, используя email и пароль."
            password = ""
            popToLogin()
        } catch let err as APIClientError {
            message = err.errorDescription
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject private var app: AppController
    @State private var profile: UserProfile?
    @State private var loading = false
    @State private var loadError: String?

    var body: some View {
        Group {
            if loading && profile == nil {
                ProgressView("Загрузка профиля…")
            } else if let profile {
                Form {
                    Section("Аккаунт") {
                        LabeledContent("Имя", value: profile.fullName)
                        LabeledContent("Email", value: profile.email)
                        LabeledContent("Роль", value: profile.role)
                    }
                    Section("Маршруты") {
                        NavigationLink("Сохраненные маршруты") {
                            SavedRoutesView()
                        }
                    }
                    Section("Настройки") {
                        NavigationLink("Оформление") {
                            SettingsView()
                        }
                    }
                    if profile.role.lowercased() == "admin" {
                        Section("Администрирование") {
                            NavigationLink("Панель администратора") {
                                AdminPanelView()
                            }
                        }
                    }
                    Section {
                        Button("Выйти", role: .destructive) {
                            Task { await signOut() }
                        }
                    }
                }
            } else if let err = loadError {
                ContentUnavailableView {
                    Label("Не удалось загрузить профиль", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(err)
                } actions: {
                    Button("Повторить") {
                        loadError = nil
                        Task { await load(force: true) }
                    }
                }
            } else {
                ContentUnavailableView("Нет данных профиля", systemImage: "person.crop.circle")
            }
        }
        .navigationTitle("Профиль")
        .task { await load(force: false) }
        .refreshable { await load(force: true) }
    }

    private func load(force: Bool) async {
        if loading && !force { return }
        loading = true
        loadError = nil
        defer { loading = false }
        do {
            profile = try await app.client.me()
        } catch {
            profile = nil
            loadError = (error as? APIClientError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func signOut() async {
        try? await app.client.logout()
        await app.markGuest()
    }
}
