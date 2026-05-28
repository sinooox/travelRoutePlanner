import SwiftUI

/// Пресеты акцентного цвета (храним как RRGGBB в `app_accent_hex`).
enum AppAccent: String, CaseIterable, Identifiable {
    case blue = "47A3F2"
    case teal = "2EC4B6"
    case orange = "FF9F1C"
    case purple = "7B5CDE"
    case rose = "E85D75"
    case green = "38B000"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: return "Синий"
        case .teal: return "Бирюзовый"
        case .orange: return "Оранжевый"
        case .purple: return "Фиолетовый"
        case .rose: return "Розовый"
        case .green: return "Зелёный"
        }
    }
}
