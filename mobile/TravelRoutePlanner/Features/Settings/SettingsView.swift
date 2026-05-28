import SwiftUI

struct SettingsView: View {
    @AppStorage("app_theme") private var appThemeRaw = AppTheme.dark.rawValue
    @AppStorage("app_accent_hex") private var accentHex = AppAccent.blue.rawValue

    private var selectedAccent: AppAccent {
        AppAccent(rawValue: accentHex) ?? .blue
    }

    var body: some View {
        Form {
            Section("Оформление") {
                Picker("Тема", selection: $appThemeRaw) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.title).tag(theme.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
            Section("Акцентный цвет") {
                Picker(selection: $accentHex) {
                    ForEach(AppAccent.allCases) { a in
                        Label {
                            Text(a.title)
                        } icon: {
                            Circle()
                                .fill(Color(hex: a.rawValue) ?? .blue)
                                .frame(width: 14, height: 14)
                        }
                        .tag(a.rawValue)
                    }
                } label: {
                    HStack {
                        Text("Цвет кнопок и ссылок")
                        Spacer(minLength: 8)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: accentHex) ?? .blue)
                                .frame(width: 12, height: 12)
                            Text(selectedAccent.title)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .pickerStyle(.menu)
            }
        }
        .navigationTitle("Настройки")
    }
}
