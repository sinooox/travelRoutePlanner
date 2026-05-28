import Foundation

/// Каноническое имя транспортного режима. Хранится в БД и API в lowercase-форме.
enum TransportMode: String, CaseIterable, Sendable, Hashable, Codable {
    case walk
    case bike
    case metro
    case car
    case bus
    case train
    case ferry
    case plane

    var displayName: String {
        switch self {
        case .walk: return "Пешком"
        case .bike: return "Велосипед"
        case .metro: return "Метро"
        case .car: return "Автомобиль"
        case .bus: return "Автобус"
        case .train: return "Поезд"
        case .ferry: return "Паром"
        case .plane: return "Самолёт"
        }
    }

    static let allRawValues: Set<String> = Set(TransportMode.allCases.map(\.rawValue))
}

/// Справочник характеристик транспортных режимов.
///
/// Используется для синтеза ребра между двумя городами, когда в БД нет фактического
/// `CityEdge`: время в пути и стоимость считаются по реалистичным средним скоростям
/// и базовому overhead (регистрация / посадка / подъезды). Это даёт стабильную и
/// объяснимую модель без внешних роутинговых API.
///
/// Все коэффициенты при необходимости можно вынести в БД (таблица `transport_mode_specs`),
/// но для текущей продуктовой задачи статической таблицы достаточно: средние скорости
/// устойчивы на горизонте лет и легко проверяются юнит-тестами.
enum TransportSpec {
    /// Средняя крейсерская скорость, км/ч (включая остановки/пробки в типовом сценарии).
    static func averageSpeedKmh(_ mode: TransportMode) -> Double {
        switch mode {
        case .walk: return 4.5
        case .bike: return 15
        case .metro: return 35
        case .car: return 75
        case .bus: return 60
        case .train: return 95
        case .ferry: return 35
        case .plane: return 720
        }
    }

    /// Базовый overhead (мин): подъезд к станции/аэропорту, ожидание, посадка-высадка.
    static func overheadMinutes(_ mode: TransportMode) -> Int {
        switch mode {
        case .walk: return 0
        case .bike: return 5
        case .metro: return 5
        case .car: return 10
        case .bus: return 20
        case .train: return 30
        case .ferry: return 60
        case .plane: return 180
        }
    }

    /// Минимальная дистанция, на которой применение режима оправдано.
    /// Самолёт ниже 250 км теряет смысл; поезд ниже 25 км обычно проигрывает машине.
    static func minDistanceKm(_ mode: TransportMode) -> Double {
        switch mode {
        case .walk: return 0
        case .bike: return 0
        case .metro: return 0
        case .car: return 0
        case .bus: return 0
        case .train: return 25
        case .ferry: return 5
        case .plane: return 250
        }
    }

    /// Максимальная дистанция, на которой режим физически реалистичен (км).
    static func maxDistanceKm(_ mode: TransportMode) -> Double {
        switch mode {
        case .walk: return 30
        case .bike: return 100
        case .metro: return 50
        case .car: return 1_500
        case .bus: return 1_000
        case .train: return 4_000
        case .ferry: return 800
        case .plane: return 12_000
        }
    }

    /// Условный комфорт-индекс [0..1] (используется как тай-брейк, не как жёсткий фильтр).
    static func comfort(_ mode: TransportMode) -> Double {
        switch mode {
        case .walk: return 0.45
        case .bike: return 0.40
        case .metro: return 0.55
        case .car: return 0.65
        case .bus: return 0.55
        case .train: return 0.80
        case .ferry: return 0.60
        case .plane: return 0.70
        }
    }

    /// Расчёт времени в пути по режиму. Возвращает nil, если режим не подходит
    /// под дистанцию (вне `[minDistanceKm, maxDistanceKm]`).
    static func travelTimeMinutes(mode: TransportMode, distanceKm: Double) -> Int? {
        guard distanceKm >= 0 else { return nil }
        guard distanceKm <= maxDistanceKm(mode) else { return nil }
        guard distanceKm >= minDistanceKm(mode) else { return nil }
        let speed = averageSpeedKmh(mode)
        let cruise = distanceKm / speed * 60
        let overhead = Double(overheadMinutes(mode))
        return Int((cruise + overhead).rounded(.up))
    }

    /// Все режимы, физически применимые на расстоянии.
    static func feasibleModes(distanceKm: Double) -> [TransportMode] {
        TransportMode.allCases.filter { mode in
            distanceKm <= maxDistanceKm(mode) && distanceKm >= minDistanceKm(mode)
        }
    }
}
