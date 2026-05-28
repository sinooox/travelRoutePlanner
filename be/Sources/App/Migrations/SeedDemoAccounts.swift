import BCrypt
import Fluent

/// Демо-аккаунты для тестов и витрины. Идемпотентна: не дублирует по email.
struct SeedDemoAccounts: AsyncMigration {
    func prepare(on database: any Database) async throws {
        let accounts: [(email: String, password: String, fullName: String, role: String)] = [
            ("demo@travelroute.local", "DemoPass2026!", "Демо пользователь", "user"),
            ("admin@travelroute.local", "AdminPass2026!", "Администратор (демо)", "admin"),
        ]
        for acc in accounts {
            if try await User.query(on: database).filter(\.$email == acc.email).first() != nil { continue }
            let hash = try Hash.make(message: acc.password).makeString()
            try await User(
                email: acc.email,
                passwordHash: hash,
                fullName: acc.fullName,
                role: acc.role,
                isActive: true
            ).save(on: database)
        }
    }

    func revert(on database: any Database) async throws {
        for email in ["demo@travelroute.local", "admin@travelroute.local"] {
            try await User.query(on: database).filter(\.$email == email).delete()
        }
    }
}
