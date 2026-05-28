import Foundation

struct TopCity: Identifiable {
    let name: String
    var id: String { name }
}

let topRussianCities: [TopCity] = [
    .init(name: "Москва"), .init(name: "Санкт-Петербург"), .init(name: "Новосибирск"), .init(name: "Екатеринбург"),
    .init(name: "Казань"), .init(name: "Нижний Новгород"), .init(name: "Челябинск"), .init(name: "Самара"),
    .init(name: "Омск"), .init(name: "Ростов-на-Дону"), .init(name: "Уфа"), .init(name: "Красноярск"),
    .init(name: "Пермь"), .init(name: "Воронеж"), .init(name: "Волгоград"), .init(name: "Краснодар"),
    .init(name: "Саратов"), .init(name: "Тюмень"), .init(name: "Тольятти"), .init(name: "Ижевск"),
    .init(name: "Барнаул"), .init(name: "Ульяновск"), .init(name: "Иркутск"), .init(name: "Хабаровск"),
    .init(name: "Ярославль"), .init(name: "Владивосток"), .init(name: "Махачкала"), .init(name: "Томск"),
    .init(name: "Оренбург"), .init(name: "Кемерово"), .init(name: "Новокузнецк"), .init(name: "Рязань"),
    .init(name: "Астрахань"), .init(name: "Набережные Челны"), .init(name: "Пенза"), .init(name: "Киров"),
    .init(name: "Липецк"), .init(name: "Чебоксары"), .init(name: "Тула"), .init(name: "Калининград"),
    .init(name: "Курск"), .init(name: "Улан-Удэ"), .init(name: "Ставрополь"), .init(name: "Магнитогорск"),
    .init(name: "Тверь"), .init(name: "Иваново"), .init(name: "Брянск"), .init(name: "Белгород"),
    .init(name: "Сургут"), .init(name: "Владимир"),
]

let routeCategoryCodes: [(code: String, title: String)] = [
    ("history", "История"),
    ("architecture", "Архитектура"),
    ("science", "Наука"),
    ("nature", "Природа"),
    ("art", "Искусство"),
    ("food", "Еда"),
    ("family", "Семья"),
]
