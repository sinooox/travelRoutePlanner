import Fluent
import FluentSQL

struct AddPOIImageURL: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(POI.schema)
            .field("image_url", .string)
            .update()

        guard let sql = database as? any SQLDatabase else { return }
        try await sql.raw(
            """
            UPDATE pois
            SET image_url = CASE name
              WHEN 'Red Square' THEN 'https://images.unsplash.com/photo-1513326738677-b964603b136d?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Tretyakov Gallery' THEN 'https://images.unsplash.com/photo-1561214115-f2f134cc4912?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Travel Palace' THEN 'https://images.unsplash.com/photo-1577083552431-6e5fd01aa342?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Kremlin of Novgorod' THEN 'https://images.unsplash.com/photo-1590674899484-d5640e854abe?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Hermitage Museum' THEN 'https://images.unsplash.com/photo-1529429611273-3f762346ff84?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Peterhof Palace' THEN 'https://images.unsplash.com/photo-1479839672679-a46483c0e7c8?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Pskov Krom' THEN 'https://images.unsplash.com/photo-1526481280695-3c46976f57f4?auto=format&fit=crop&w=1200&q=80'
              WHEN 'Vyborg Castle' THEN 'https://images.unsplash.com/photo-1467269204594-9661b134dd2b?auto=format&fit=crop&w=1200&q=80'
              ELSE image_url
            END
            """
        ).run()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(POI.schema)
            .deleteField("image_url")
            .update()
    }
}
