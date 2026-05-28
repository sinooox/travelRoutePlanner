# TravelRoutePlanner Backend API

Backend на Vapor 4 / Swift 6 для подбора туристических маршрутов по
городу старта, длительности поездки, интересам и набору транспортных режимов.

- API префикс: `/api/v1`
- Формат: `application/json`, поля в `snake_case`
- Авторизация: JWT (access + refresh)
- Алгоритм: beam-search версии **`beam-v2`** (см. `RouteAlgorithmVersion.current`)

## Содержание

- [Запуск](#запуск)
- [Архитектура](#архитектура)
- [Алгоритм подбора](#алгоритм-подбора)
- [Транспортные режимы](#транспортные-режимы)
- [Endpoints](#endpoints)
- [Тестирование](#тестирование)

---

## Запуск

```bash
cd be/travelRoutePlanner
echo 'JWT_SECRET=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef' > .env
docker compose up --build -d
```

Health-check: `curl http://127.0.0.1:8080/healthz`.

Образ собирается в три стадии (`deps → build → runtime`); финальный образ ~600 МБ
(вместо ~10 ГБ при `docker save` полного `swift:noble`-toolchain).

### Переменные окружения

| Переменная | По умолчанию | Назначение |
|---|---|---|
| `JWT_SECRET` | — (обязательно) | Секрет HS256 (≥32 символа) |
| `DATABASE_HOST` | `localhost` | Хост Postgres |
| `DATABASE_PORT` | `5432` | Порт Postgres |
| `DATABASE_USERNAME` | `vapor` | Пользователь |
| `DATABASE_PASSWORD` | `password` | Пароль |
| `DATABASE_NAME` | `travel_routes` | Имя БД |
| `AUTO_MIGRATE_ON_BOOT` | `false` | Если `true`, при старте применяются миграции |
| `LOG_LEVEL` | `info` | Уровень логов Vapor |
| `CORS_ORIGIN` | — | Если задан, включается `CORSMiddleware` |

---

## Архитектура

```
Sources/App/
  Algorithms/
    TransportCatalog.swift   # Скорости/overhead/диапазоны режимов транспорта
    RoutePlanner.swift       # Доменный планировщик (без Fluent)
  Services/
    RouteBuildService.swift          # Оркестратор build/get/list/rebuild
    RoutePlanInputAssembler.swift    # БД → PlanInput (bbox + haversine + категории)
    RouteCacheRepository.swift       # Кэш + advisory-lock
    RoutePersister.swift             # Сохранение результата (одной транзакцией)
    RouteResponseAssembler.swift     # БД → RouteBuildResponse
    AuthService.swift                # Регистрация / login / refresh / logout
    CatalogService.swift             # GET /cities, /cities/{id}, /pois
  Controllers/                      # HTTP-уровень, тонкие
  DTO/                              # Content-структуры запросов и ответов
  Models/                           # Fluent-модели
  Migrations/                       # AsyncMigration
  Utils/
    GeoDistance.swift               # Haversine (Sendable)
    RequestHash.swift               # SHA-256 параметров + algorithmVersion
```

### Ключевые свойства реализации

- **Доменный модуль изолирован от БД.** `RoutePlanner` принимает только snapshot-структуры. Это даёт детерминированные unit-тесты без Postgres.
- **Advisory-lock на параллельные `force_rebuild` одного `(user, hash)`.** Гонка типа «одновременно удалили + пересоздали» больше невозможна.
- **`Task.detached(priority: .userInitiated)` для CPU-нагрузки.** Beam-search не блокирует event-loop NIO.
- **Все индексы и unique constraints.** В частности `(user_id, request_hash)` — уникальный, что и обеспечивает идемпотентность кэша.

---

## Алгоритм подбора

### Вход

Поля API → `NormalizedRouteRequest` → `RoutePlanner.PlanInput`:

- `originCityId` — обязательно;
- `categories[]` — пользовательские интересы (`history`, `architecture`, `science`, `nature`, `art`, `food`, `family`);
- `tripDays` — 1…30;
- `maxDailyTravelHours` — 1…24, лимит перемещения за один день;
- `transportModes[]` — подмножество восьми режимов (см. ниже);
- `season` — `spring|summer|autumn|winter`;
- `travelStyle` — `relaxed|balanced|intense` (влияет на бюджет POI на день и общий множитель скоринга);
- `isRoundTrip` — заканчивать в городе старта;
- `forceRebuild` — игнорировать кэш.

### Шаги

1. **Кэш и advisory-lock.** По `(user_id, request_hash)` берётся `pg_advisory_xact_lock`. Если кэш существует и `force_rebuild=false` — возвращается без пересчёта. Хэш включает `RouteAlgorithmVersion.current`, чтобы апгрейд логики автоматически инвалидировал старые маршруты.
2. **Сборка снапшота из БД.** `RoutePlanInputAssembler`:
   - Bounding-box по `(lat, lon)` (1° ≈ 111 км, dLon корректируется на `cos(lat)`), затем точный haversine — только города в радиусе.
   - Все рёбра между этими городами — одним запросом.
   - Все POI с категориями — одним запросом, с маппингом `seasonality`.
3. **Beam-search цепочки городов** (`RoutePlanner.buildBestChain`):
   - Стартовое состояние — `[origin]`. На каждом шаге кандидаты собираются стабильно (отсортированы по `id`), оценка пересчитывается один раз и хранится в `BeamState`.
   - Тай-брейкер: `(score desc, travelMin asc, lastCity asc)` — алгоритм **детерминирован**.
   - `maxRadiusKm` и `maxJumpKm` зависят от выбранных режимов: разрешён `plane` — летим до 12 000 км, только `walk` — до 30 км.
   - При `roundTrip=true` цепочка строится длиной `tripDays-1`, последний день — origin.
4. **Распределение POI по дням** (`scheduleDays`):
   - Для каждого дня вызывается `pickPOIs(for: city, budgetMin: visitBudget, excluding: usedPoiIds)`.
   - `usedPoiIds` накапливается между днями — повторов не будет, даже если города повторяются.
   - Бюджет дня = `10ч * visitBudgetFactor(travelStyle)` минут, который ограничивает суммарное `Σ visit_duration_min`.
5. **Скоринг.**
   - `cityThemeScore`: `Σ (weight*(1+popularity) * seasonality * styleMul)`, нормализован через `log2(1+n)/n` — сильное насыщение, диверсификация даёт `+8%` за уникальную категорию.
   - `totalScore`: `1 - exp(-max(0, ΣpoiScore - segmentPenalty)/4)` ∈ [0..1].
   - `coverage`: доля релевантных POI среди всех POI рассмотренных городов.
6. **Объяснимость.**
   - `summary` — человеческая фраза вида «Маршрут на 4 дн., города: Москва → СПб → Казань; транспорт: Самолёт; покрытие интересов: 85%».
   - `warnings[]` — машинно-читаемые коды: `no_category_match`, `low_coverage`, `single_city_fallback`, `city_repeated`, `travel_budget_exceeded`, `round_trip_broken`, `empty_pois`. Используются клиентом для контекстных подсказок.

### Конфликты параметров

- Если выбраны только walk/metro и `tripDays>1` без рядом расположенных городов — алгоритм возвращает план «один город × N дней» с уникальными POI на каждый и warning `single_city_fallback`. Это лучше, чем 422.
- Если ни один POI ни в одном городе не подходит — возвращается warning `no_category_match` и общий маршрут без выбора по интересам.
- Если перелёт превышает `maxDailyTravelHours * 60` минут — ребро отбрасывается на этапе beam.

---

## Транспортные режимы

Реализованы в `Algorithms/TransportCatalog.swift`. Расчёт времени синтетического ребра:
`travelMin = ceil(distanceKm / averageSpeedKmh * 60) + overheadMinutes`.

| Режим | Скорость, км/ч | Overhead, мин | Диапазон, км | Комфорт |
|---|---:|---:|---|---:|
| walk | 4.5 | 0 | 0…30 | 0.45 |
| bike | 15 | 5 | 0…100 | 0.40 |
| metro | 35 | 5 | 0…50 | 0.55 |
| car | 75 | 10 | 0…1 500 | 0.65 |
| bus | 60 | 20 | 0…1 000 | 0.55 |
| train | 95 | 30 | 25…4 000 | 0.80 |
| ferry | 35 | 60 | 5…800 | 0.60 |
| plane | 720 | 180 | 250…12 000 | 0.70 |

Эта таблица — не просто «средняя скорость», а реалистичная аппроксимация суммарного
времени поездки «дверь-в-дверь» с учётом трансфера/регистрации. Калибруется
независимо от внешних роутинговых API; при необходимости заменяется
интеграцией (Google Routes, Yandex.Maps) без изменения публичных контрактов.

---

## Endpoints

### Авторизация

- `POST /api/v1/auth/register` — `{ email, password, full_name }` → `TokenResponse`
- `POST /api/v1/auth/login` — `{ email, password }` → `TokenResponse`
- `POST /api/v1/auth/refresh` — `{ refresh_token }` или cookie
- `POST /api/v1/auth/logout` — Bearer и/или `refresh_token` в body
- `GET /api/v1/auth/me` — текущий пользователь

### Каталог

- `GET /api/v1/cities?q=&country=&region=&limit=&offset=` — пагинированный список
- `GET /api/v1/cities/{cityId}` — детали города + распределение POI по категориям
- `GET /api/v1/cities/{cityId}/pois?category=&limit=&offset=`

### Маршруты

#### `POST /api/v1/routes/build`

Запрос:

```json
{
  "origin_city_id": 1,
  "categories": ["history", "art"],
  "trip_days": 4,
  "max_daily_travel_hours": 8,
  "transport_modes": ["plane", "train"],
  "season": "summer",
  "travel_style": "balanced",
  "is_round_trip": true,
  "force_rebuild": false
}
```

Ответ (`200`):

```json
{
  "route_id": "F2F0…",
  "status": "done",
  "total_score": 0.99,
  "coverage": 0.85,
  "explanation": "Маршрут на 4 дн., города: Москва → Санкт-Петербург → Казань; транспорт: Самолёт; покрытие интересов: 85%",
  "warnings": [],
  "cities": [{ "city_id": 1, "name": "Москва", "stay_hours": 8, "pois": [...] }],
  "segments": [{ "from_city_id": 1, "to_city_id": 8, "distance_km": 700, "travel_time_min": 239, "transport_mode": "plane" }],
  "days": [{ "day_index": 1, "city_id": 1, "pois": [...] }]
}
```

Ошибки:

- `400 validation` — невалидные `transport_modes` / `categories` / границы.
- `404 city` — `origin_city_id` не найден.
- `401` — нет/невалидный access.
- `403 route` — попытка обратиться к чужому маршруту.

Идемпотентность: одинаковые параметры одного пользователя дают один и тот же `route_id`. Сменить параметры либо принудительно пересобрать → `force_rebuild: true`.

#### Остальные

- `GET /api/v1/routes` — список маршрутов; query: `limit`, `offset`, `status`, `saved`.
- `GET /api/v1/routes/{routeId}` — детали.
- `POST /api/v1/routes/{routeId}/rebuild` — пересборка с частичными overrides (тело опционально).
- `POST /api/v1/routes/{routeId}/save` / `DELETE …/save` — закладка маршрута.

### Админ (требуется роль `admin`)

- `GET /api/v1/admin/users`, `PATCH /api/v1/admin/users/{id}/role`
- `POST /api/v1/admin/cities`
- `POST /api/v1/admin/pois`, `PATCH /api/v1/admin/pois/{id}`

---

## Тестирование

```bash
swift test --package-path be/travelRoutePlanner --filter RoutePlannerTests
```

Покрыто:

- `testRequestHashIsCaseAndOrderInsensitive` — стабильный кэш.
- `testRequestHashChangesOnAlgorithmVersion` — автоматическая инвалидация кэша при апгрейде.
- `testTransportCatalogRejectsImpossibleModes` / `testTransportPlaneIncludesOverhead` — корректная физическая модель транспорта.
- `testEmptyCategoryCoverageMarksWarning` — машинно-читаемое предупреждение.
- `testRepeatedCityProducesDistinctPOIsPerDay` — антидубликаты POI по дням.
- `testDeterministicChainOnEqualScores` — стабильный порядок при равных оценках.
- `testRoundTripEndsAtOrigin` — корректное замыкание.
- `testWalkOnlyCannotChainAcrossCountry` — невозможность синтезировать длинные walk-рёбра.
- `testPlaneAllowsLongJumps` — самолёт связывает удалённые города.
- `testSeasonalityAffectsPOIScore` — сезонность POI меняет приоритет.
- `testVisitBudgetLimitsPOIs` — соблюдение временного бюджета дня.
- `testSummaryReadsLikeHumanText` — читаемая сводка.
- `testPickPOIsExcludesIds` — корректное исключение.

Mobile-side decoding/UI:

```bash
cd mobile
xcodebuild -project TravelRoutePlanner.xcodeproj \
  -scheme TravelRoutePlanner \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  test -skip-testing:TravelRoutePlannerTests/APIIntegrationTests
```
