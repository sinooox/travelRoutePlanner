import Fluent
import FluentPostgresDriver
import JWT
import PostgresKit
import Vapor

public func configure(_ app: Application) async throws {
    app.middleware.use(ErrorMiddleware())
    app.middleware.use(FileMiddleware(publicDirectory: app.directory.publicDirectory))

    if let cors = Environment.get("CORS_ORIGIN"), !cors.isEmpty {
        let methods: [HTTPMethod] = [.GET, .POST, .PUT, .OPTIONS, .DELETE, .PATCH]
        let headers: [HTTPHeaders.Name] = [
            .accept, .authorization, .contentType, .origin, .xRequestedWith, .cookie,
        ]
        let configuration = CORSMiddleware.Configuration(
            allowedOrigin: .custom(cors),
            allowedMethods: methods,
            allowedHeaders: headers,
            allowCredentials: true
        )
        app.middleware.use(CORSMiddleware(configuration: configuration))
    }

    let dbHost = Environment.get("DATABASE_HOST") ?? "localhost"
    let dbPort = Environment.get("DATABASE_PORT").flatMap(Int.init(_:)) ?? 5432
    let dbUser = Environment.get("DATABASE_USERNAME") ?? "vapor"
    let dbPass = Environment.get("DATABASE_PASSWORD") ?? "password"
    let dbName = Environment.get("DATABASE_NAME") ?? "travel_routes"
    let sqlConfig = SQLPostgresConfiguration(
        hostname: dbHost,
        port: dbPort,
        username: dbUser,
        password: dbPass,
        database: dbName,
        tls: .disable
    )
    let dbFactory = DatabaseConfigurationFactory.postgres(
        configuration: sqlConfig,
        maxConnectionsPerEventLoop: 1,
        connectionPoolTimeout: .seconds(10),
        pruneInterval: nil,
        sqlLogLevel: .info
    )
    app.databases.use(dbFactory, as: .psql)

    app.migrations.add(CreateUser())
    app.migrations.add(CreateRefreshToken())
    app.migrations.add(CreateRevokedAccessToken())
    app.migrations.add(CreatePOICategory())
    app.migrations.add(CreateCity())
    app.migrations.add(CreatePOI())
    app.migrations.add(AddPOIAddress())
    app.migrations.add(AddPOIImageURL())
    app.migrations.add(CreatePOICategoryLink())
    app.migrations.add(CreateCityEdge())
    app.migrations.add(CreateRouteRequest())
    app.migrations.add(AddRouteRequestRoundTrip())
    app.migrations.add(FixRouteRequestCategoriesColumn())
    app.migrations.add(FixRouteRequestUniquePerUser())
    app.migrations.add(CreateRoute())
    app.migrations.add(AddRouteSavedFlag())
    app.migrations.add(CreateRouteDay())
    app.migrations.add(CreateRouteDayPOI())
    app.migrations.add(CreateRouteSegment())
    app.migrations.add(SeedDemoData())
    app.migrations.add(NormalizeRussianCities())
    app.migrations.add(SeedMajorCityPOIs())
    app.migrations.add(SeedRichCatalog())
    app.migrations.add(SeedDemoAccounts())

    if Environment.get("AUTO_MIGRATE_ON_BOOT") == "true" {
        try await app.autoMigrate()
    }

    let jwtSecret = try JWTSecrets.signingKey(from: app.environment)
    app.jwt.signers.use(.hs256(key: jwtSecret))

    try routes(app)
}
