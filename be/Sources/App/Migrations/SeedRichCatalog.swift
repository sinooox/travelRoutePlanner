import Fluent
import FluentSQL
import Foundation

/// Заполняет каталог POI и рёбра (бизнес-данные) ради осмысленных рекомендаций
/// для реальных пользователей. Идемпотентна: ничего не дублирует.
struct SeedRichCatalog: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await normalizeLegacyNames(on: database)
        try await mergeDuplicateCities(on: database)
        try await ensureMissingCities(on: database)
        try await ensureCategories(on: database)
        try await ensurePOIs(on: database)
        try await ensureEdges(on: database)
    }

    /// Лечит исторический баг `NormalizeRussianCities`: до UPDATE имени `Moscow → Москва`
    /// миграция вставляла отдельную «Москва» (точно так же для СПб и Твери), порождая дубликат.
    /// Объединяем все ссылки на дубликаты в город с минимальным id.
    private func mergeDuplicateCities(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { return }
        try await sql.raw(
            """
            DO $$
            DECLARE
              rec RECORD;
              keep BIGINT;
              dup BIGINT;
              dup_ids BIGINT[];
            BEGIN
              FOR rec IN
                SELECT name, MIN(id) AS keep_id, ARRAY_AGG(id ORDER BY id) AS ids
                FROM cities GROUP BY name HAVING COUNT(*) > 1
              LOOP
                keep := rec.keep_id;
                dup_ids := ARRAY(SELECT unnest(rec.ids) EXCEPT SELECT keep);
                IF cardinality(dup_ids) = 0 THEN CONTINUE; END IF;

                FOREACH dup IN ARRAY dup_ids LOOP
                  DELETE FROM city_edges WHERE from_city_id = dup OR to_city_id = dup;
                  UPDATE pois SET city_id = keep WHERE city_id = dup;
                  UPDATE route_requests SET origin_city_id = keep WHERE origin_city_id = dup;
                  UPDATE route_days SET city_id = keep WHERE city_id = dup;
                  UPDATE route_segments SET from_city_id = keep WHERE from_city_id = dup;
                  UPDATE route_segments SET to_city_id = keep WHERE to_city_id = dup;
                  DELETE FROM cities WHERE id = dup;
                END LOOP;
              END LOOP;
            END $$;
            """
        ).run()
    }

    private func normalizeLegacyNames(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { return }
        let pairs: [(legacy: String, russian: String)] = [
            ("Veliky Novgorod", "Великий Новгород"),
            ("Pskov", "Псков"),
            ("Vyborg", "Выборг"),
        ]
        for pair in pairs {
            try await sql.raw("UPDATE cities SET name = \(bind: pair.russian) WHERE name = \(bind: pair.legacy)").run()
        }
    }

    private func ensureMissingCities(on database: any Database) async throws {
        let extra: [(String, String, Double, Double, Int)] = [
            ("Сочи", "Южный", 43.6028, 39.7342, 460_000),
            ("Калуга", "Центральный", 54.5293, 36.2754, 332_000),
            ("Великий Новгород", "Северо-Западный", 58.5213, 31.2755, 220_000),
            ("Псков", "Северо-Западный", 57.8136, 28.3496, 200_000),
            ("Выборг", "Северо-Западный", 60.7136, 28.7528, 75_000),
        ]
        for c in extra {
            if try await City.query(on: database).filter(\.$name == c.0).first() != nil { continue }
            try await City(
                name: c.0,
                country: "Russia",
                region: c.1,
                lat: c.2,
                lon: c.3,
                population: c.4,
                transportHubScore: 65,
                avgStayHours: 7
            ).save(on: database)
        }
    }

    func revert(on database: any Database) async throws {}

    // MARK: - Categories

    private func ensureCategories(on database: any Database) async throws {
        let needed: [(String, String)] = [
            ("history", "История"),
            ("architecture", "Архитектура"),
            ("science", "Наука"),
            ("nature", "Природа"),
            ("art", "Искусство"),
            ("food", "Еда"),
            ("family", "Семья"),
        ]
        for (code, name) in needed {
            if try await POICategory.query(on: database).filter(\.$code == code).first() == nil {
                try await POICategory(code: code, name: name).save(on: database)
            }
        }
    }

    // MARK: - POIs

    private struct POIRow {
        let cityName: String
        let name: String
        let lat: Double
        let lon: Double
        let weight: Double
        let popularity: Double
        let duration: Int
        let categories: [String]
        let address: String?
        let imageURL: String?
        let description: String?
    }

    private func ensurePOIs(on database: any Database) async throws {
        let rows = poiCatalog()
        for row in rows {
            guard let city = try await City.query(on: database).filter(\.$name == row.cityName).first(),
                  let cityId = city.id
            else { continue }
            // Идемпотентность: уникальная пара (city, name).
            if try await POI.query(on: database).filter(\.$city.$id == cityId).filter(\.$name == row.name).first() != nil {
                continue
            }
            let poi = POI(
                cityID: cityId,
                name: row.name,
                description: row.description,
                address: row.address,
                imageURL: row.imageURL,
                lat: row.lat,
                lon: row.lon,
                weight: row.weight,
                popularity: row.popularity,
                visitDurationMin: row.duration
            )
            try await poi.save(on: database)
            guard let poiId = poi.id else { continue }
            for code in row.categories {
                guard let cat = try await POICategory.query(on: database).filter(\.$code == code).first(),
                      let catId = cat.id
                else { continue }
                _ = try? await POICategoryLink(poiID: poiId, categoryID: catId).save(on: database)
            }
        }
    }

    // MARK: - Edges

    private struct EdgeRow {
        let from: String
        let to: String
        let distanceKm: Double
        let travelMin: Int
        let modes: [String]
    }

    private func ensureEdges(on database: any Database) async throws {
        let rows = edgeCatalog()
        for row in rows {
            guard let f = try await City.query(on: database).filter(\.$name == row.from).first(),
                  let t = try await City.query(on: database).filter(\.$name == row.to).first(),
                  let fromId = f.id, let toId = t.id
            else { continue }
            let exists = try await CityEdge.query(on: database)
                .filter(\.$id.$fromCity.$id == fromId)
                .filter(\.$id.$toCity.$id == toId)
                .first() != nil
            if !exists {
                try await CityEdge(
                    fromCityID: fromId,
                    toCityID: toId,
                    distanceKm: row.distanceKm,
                    travelTimeMin: row.travelMin,
                    transportModes: row.modes,
                    basePenalty: 0.5
                ).save(on: database)
            }
            // Симметричное ребро.
            let reverseExists = try await CityEdge.query(on: database)
                .filter(\.$id.$fromCity.$id == toId)
                .filter(\.$id.$toCity.$id == fromId)
                .first() != nil
            if !reverseExists {
                try await CityEdge(
                    fromCityID: toId,
                    toCityID: fromId,
                    distanceKm: row.distanceKm,
                    travelTimeMin: row.travelMin,
                    transportModes: row.modes,
                    basePenalty: 0.5
                ).save(on: database)
            }
        }
    }

    // MARK: - Static data

    private func poiCatalog() -> [POIRow] {
        [
            // Москва
            POIRow(cityName: "Москва", name: "Парк Зарядье", lat: 55.7517, lon: 37.6291, weight: 1.3, popularity: 0.95, duration: 120, categories: ["nature", "architecture", "family"], address: "Москва, ул. Варварка, 6с1", imageURL: nil, description: "Парк рядом с Кремлём и панорамным мостом."),
            POIRow(cityName: "Москва", name: "Музей космонавтики", lat: 55.8295, lon: 37.6394, weight: 1.2, popularity: 0.9, duration: 120, categories: ["science", "history", "family"], address: "Москва, проспект Мира, 111", imageURL: nil, description: "Главный научный музей о полётах в космос."),
            POIRow(cityName: "Москва", name: "ВДНХ", lat: 55.8285, lon: 37.6326, weight: 1.1, popularity: 0.85, duration: 240, categories: ["architecture", "family", "science"], address: "Москва, проспект Мира, 119", imageURL: nil, description: "Огромный павильонный комплекс и парк."),
            POIRow(cityName: "Москва", name: "Большой театр", lat: 55.7601, lon: 37.6186, weight: 1.4, popularity: 0.95, duration: 180, categories: ["art", "history", "architecture"], address: "Москва, Театральная пл., 1", imageURL: nil, description: "Один из главных театров оперы и балета."),
            POIRow(cityName: "Москва", name: "Даниловский рынок", lat: 55.7155, lon: 37.6249, weight: 1.0, popularity: 0.8, duration: 90, categories: ["food", "family"], address: "Москва, Мытная ул., 74", imageURL: nil, description: "Гастрономический рынок с фуд-кортами."),

            // Санкт-Петербург
            POIRow(cityName: "Санкт-Петербург", name: "Русский музей", lat: 59.9389, lon: 30.3320, weight: 1.4, popularity: 0.95, duration: 180, categories: ["art", "history"], address: "СПб, Инженерная ул., 4", imageURL: nil, description: "Крупнейшая коллекция русского искусства."),
            POIRow(cityName: "Санкт-Петербург", name: "Петропавловская крепость", lat: 59.9500, lon: 30.3167, weight: 1.3, popularity: 0.9, duration: 150, categories: ["history", "architecture", "family"], address: "СПб, Заячий остров", imageURL: nil, description: "Старейшее сооружение города."),
            POIRow(cityName: "Санкт-Петербург", name: "Кунсткамера", lat: 59.9415, lon: 30.3043, weight: 1.1, popularity: 0.8, duration: 120, categories: ["science", "history", "family"], address: "СПб, Университетская наб., 3", imageURL: nil, description: "Первый российский научный музей."),
            POIRow(cityName: "Санкт-Петербург", name: "Парк Сосновка", lat: 60.0244, lon: 30.3531, weight: 0.9, popularity: 0.65, duration: 120, categories: ["nature", "family"], address: "СПб, Сосновка", imageURL: nil, description: "Большой лесопарк на севере города."),
            POIRow(cityName: "Санкт-Петербург", name: "Сытный рынок", lat: 59.9551, lon: 30.3033, weight: 0.95, popularity: 0.7, duration: 60, categories: ["food"], address: "СПб, Сытнинская пл., 3/5", imageURL: nil, description: "Исторический городской рынок."),

            // Казань
            POIRow(cityName: "Казань", name: "Казанский кремль", lat: 55.7989, lon: 49.1054, weight: 1.4, popularity: 0.95, duration: 180, categories: ["history", "architecture"], address: "Казань, Кремль", imageURL: nil, description: "Объект Всемирного наследия ЮНЕСКО."),
            POIRow(cityName: "Казань", name: "Свияжск", lat: 55.7715, lon: 48.6585, weight: 1.2, popularity: 0.85, duration: 240, categories: ["history", "architecture", "nature"], address: "Республика Татарстан, остров Свияжск", imageURL: nil, description: "Остров-град с уникальной архитектурой."),
            POIRow(cityName: "Казань", name: "Татарская национальная кухня (Туган Авылым)", lat: 55.7849, lon: 49.1196, weight: 1.0, popularity: 0.8, duration: 90, categories: ["food", "family"], address: "Казань, Туфана Миннуллина, 14", imageURL: nil, description: "Этнокомплекс с национальной кухней."),
            POIRow(cityName: "Казань", name: "Парк Горького", lat: 55.7912, lon: 49.1337, weight: 0.9, popularity: 0.7, duration: 90, categories: ["nature", "family"], address: "Казань, ул. Николая Ершова", imageURL: nil, description: "Городской парк отдыха."),

            // Новосибирск
            POIRow(cityName: "Новосибирск", name: "Новосибирский зоопарк", lat: 55.0539, lon: 82.9152, weight: 1.2, popularity: 0.9, duration: 180, categories: ["nature", "family", "science"], address: "Новосибирск, ул. Тимирязева, 71/1", imageURL: nil, description: "Один из крупнейших зоопарков России."),
            POIRow(cityName: "Новосибирск", name: "Новосибирский театр оперы и балета", lat: 55.0301, lon: 82.9230, weight: 1.3, popularity: 0.85, duration: 180, categories: ["art", "architecture"], address: "Новосибирск, Красный проспект, 36", imageURL: nil, description: "Самое большое театральное здание России."),
            POIRow(cityName: "Новосибирск", name: "Академгородок", lat: 54.8453, lon: 83.0975, weight: 1.1, popularity: 0.75, duration: 240, categories: ["science", "nature", "history"], address: "Новосибирск, Академгородок", imageURL: nil, description: "Научный центр Сибирского отделения РАН."),

            // Екатеринбург
            POIRow(cityName: "Екатеринбург", name: "Храм-на-Крови", lat: 56.8443, lon: 60.6082, weight: 1.2, popularity: 0.85, duration: 90, categories: ["history", "architecture"], address: "Екатеринбург, ул. Толмачёва, 34", imageURL: nil, description: "Крупный храм памяти царской семьи."),
            POIRow(cityName: "Екатеринбург", name: "Ельцин Центр", lat: 56.8447, lon: 60.5921, weight: 1.1, popularity: 0.8, duration: 150, categories: ["history", "art", "science"], address: "Екатеринбург, ул. Бориса Ельцина, 3", imageURL: nil, description: "Президентский центр и музей."),
            POIRow(cityName: "Екатеринбург", name: "Парк Бажова", lat: 56.8190, lon: 60.6100, weight: 0.85, popularity: 0.6, duration: 90, categories: ["nature", "family"], address: "Екатеринбург, ул. Декабристов", imageURL: nil, description: "Тихий парк в центре города."),

            // Сочи
            POIRow(cityName: "Сочи", name: "Олимпийский парк", lat: 43.4044, lon: 39.9505, weight: 1.2, popularity: 0.9, duration: 240, categories: ["family", "architecture", "history"], address: "Сочи, Адлерский район", imageURL: nil, description: "Главный парк Олимпиады-2014."),
            POIRow(cityName: "Сочи", name: "Дендрарий", lat: 43.5681, lon: 39.7409, weight: 1.0, popularity: 0.8, duration: 180, categories: ["nature", "family"], address: "Сочи, Курортный пр., 74", imageURL: nil, description: "Огромный субтропический сад."),
            POIRow(cityName: "Сочи", name: "Ресторан с черноморской кухней", lat: 43.5855, lon: 39.7203, weight: 0.95, popularity: 0.75, duration: 90, categories: ["food"], address: "Сочи, Морской порт", imageURL: nil, description: "Локальная гастрономия с морепродуктами."),

            // Калининград
            POIRow(cityName: "Калининград", name: "Кафедральный собор", lat: 54.7065, lon: 20.5117, weight: 1.3, popularity: 0.9, duration: 120, categories: ["history", "architecture"], address: "Калининград, остров Канта", imageURL: nil, description: "Готическое здание XIV века."),
            POIRow(cityName: "Калининград", name: "Куршская коса", lat: 55.0826, lon: 20.7100, weight: 1.4, popularity: 0.85, duration: 360, categories: ["nature", "family"], address: "Калининградская обл., Куршская коса", imageURL: nil, description: "Уникальный национальный парк, ЮНЕСКО."),
            POIRow(cityName: "Калининград", name: "Музей Мирового океана", lat: 54.7064, lon: 20.4970, weight: 1.1, popularity: 0.8, duration: 120, categories: ["science", "history", "family"], address: "Калининград, наб. Петра Великого, 1", imageURL: nil, description: "Морской и исследовательский музей."),
        ]
    }

    private func edgeCatalog() -> [EdgeRow] {
        [
            EdgeRow(from: "Москва", to: "Санкт-Петербург", distanceKm: 700, travelMin: 240, modes: ["train", "car", "plane", "bus"]),
            EdgeRow(from: "Москва", to: "Казань", distanceKm: 820, travelMin: 720, modes: ["train", "car", "plane", "bus"]),
            EdgeRow(from: "Москва", to: "Нижний Новгород", distanceKm: 410, travelMin: 240, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Ярославль", distanceKm: 270, travelMin: 220, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Тверь", distanceKm: 180, travelMin: 100, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Тула", distanceKm: 195, travelMin: 130, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Владимир", distanceKm: 195, travelMin: 110, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Рязань", distanceKm: 200, travelMin: 180, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Калуга", distanceKm: 190, travelMin: 180, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Москва", to: "Сочи", distanceKm: 1620, travelMin: 1500, modes: ["plane", "train"]),
            EdgeRow(from: "Москва", to: "Калининград", distanceKm: 1090, travelMin: 1500, modes: ["plane"]),
            EdgeRow(from: "Москва", to: "Екатеринбург", distanceKm: 1780, travelMin: 1620, modes: ["plane", "train"]),
            EdgeRow(from: "Москва", to: "Новосибирск", distanceKm: 3300, travelMin: 2400, modes: ["plane", "train"]),
            EdgeRow(from: "Санкт-Петербург", to: "Великий Новгород", distanceKm: 190, travelMin: 160, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Санкт-Петербург", to: "Псков", distanceKm: 280, travelMin: 240, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Санкт-Петербург", to: "Выборг", distanceKm: 140, travelMin: 110, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Санкт-Петербург", to: "Калининград", distanceKm: 950, travelMin: 1300, modes: ["plane"]),
            EdgeRow(from: "Казань", to: "Нижний Новгород", distanceKm: 400, travelMin: 360, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Казань", to: "Самара", distanceKm: 360, travelMin: 320, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Казань", to: "Уфа", distanceKm: 525, travelMin: 480, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Екатеринбург", to: "Челябинск", distanceKm: 210, travelMin: 180, modes: ["car", "bus", "train"]),
            EdgeRow(from: "Екатеринбург", to: "Тюмень", distanceKm: 320, travelMin: 270, modes: ["train", "car", "bus"]),
            EdgeRow(from: "Сочи", to: "Краснодар", distanceKm: 270, travelMin: 240, modes: ["train", "car", "bus"]),
        ]
    }
}
