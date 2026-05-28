import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Системная"
        case .light: return "Светлая"
        case .dark: return "Темная"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@main
struct TravelRoutePlannerApp: App {
    @StateObject private var appController = AppController()
    @AppStorage("app_theme") private var appThemeRaw = AppTheme.dark.rawValue
    @AppStorage("app_accent_hex") private var accentHex = AppAccent.blue.rawValue

    private var accentColor: Color {
        Color(hex: accentHex) ?? Color(red: 0.28, green: 0.64, blue: 0.95)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch appController.phase {
                case .bootstrapping:
                    ProgressView("Подключение…")
                case .guest:
                    AuthFlowRootView()
                case .authenticated:
                    MainPlannerShellView()
                }
            }
            .environmentObject(appController)
            .tint(accentColor)
            .preferredColorScheme(AppTheme(rawValue: appThemeRaw)?.colorScheme ?? .dark)
            .task {
                await appController.bootstrap()
            }
        }
    }
}
