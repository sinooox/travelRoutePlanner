import Fluent
import Vapor

public func routes(_ app: Application) throws {
    let auth = AuthController()
    let cities = CityController()
    let routesController = RouteController()
    let adminController = AdminController()
    let health = HealthController()
    let openapi = OpenAPIController()

    app.get("healthz", use: health.healthz)
    app.get("readyz", use: health.readyz)

    app.get("openapi.json", use: openapi.document)

    let v1 = app.grouped("api", "v1")

    let authGroup = v1.grouped("auth")
    authGroup.post("register", use: auth.register)
    authGroup.post("login", use: auth.login)
    authGroup.post("refresh", use: auth.refresh)
    authGroup.post("logout", use: auth.logout)

    let tokenAuth = v1.grouped(UserBearerAuthenticator())
    tokenAuth.get("auth", "me", use: auth.me)

    tokenAuth.get("cities", use: cities.list)
    tokenAuth.get("cities", ":cityId", use: cities.detail)
    tokenAuth.get("cities", ":cityId", "pois", use: cities.pois)

    tokenAuth.post("routes", "build", use: routesController.build)
    tokenAuth.get("routes", use: routesController.list)
    tokenAuth.get("routes", ":routeId", use: routesController.getOne)
    tokenAuth.post("routes", ":routeId", "rebuild", use: routesController.rebuild)
    tokenAuth.post("routes", ":routeId", "save", use: routesController.save)
    tokenAuth.delete("routes", ":routeId", "save", use: routesController.unsave)

    let admin = tokenAuth.grouped("admin")
    admin.get("users", use: adminController.users)
    admin.patch("users", ":userId", "role", use: adminController.updateUserRole)
    admin.post("cities", use: adminController.createCity)
    admin.post("pois", use: adminController.createPOI)
    admin.patch("pois", ":poiId", use: adminController.updatePOI)
}
