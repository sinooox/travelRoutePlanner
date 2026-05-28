import Fluent
import FluentSQL

/// Старые БД могли иметь `categories` как jsonb; модель Fluent ожидает `text[]`.
struct FixRouteRequestCategoriesColumn: AsyncMigration {
    func prepare(on database: any Database) async throws {
        guard let sql = database as? any SQLDatabase else { return }
        try await sql.raw(
            """
            DO $$
            DECLARE
              r RECORD;
              arr text[];
            BEGIN
              IF NOT EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = 'public' AND table_name = 'route_requests' AND column_name = 'categories'
                  AND data_type = 'jsonb'
              ) THEN
                RETURN;
              END IF;

              ALTER TABLE route_requests ADD COLUMN categories__text_arr text[];

              FOR r IN SELECT id, categories AS c FROM route_requests LOOP
                SELECT coalesce(array_agg(elem), ARRAY[]::text[]) INTO arr
                FROM jsonb_array_elements_text(r.c) AS elem;
                UPDATE route_requests SET categories__text_arr = arr WHERE id = r.id;
              END LOOP;

              ALTER TABLE route_requests DROP COLUMN categories;
              ALTER TABLE route_requests RENAME COLUMN categories__text_arr TO categories;
              ALTER TABLE route_requests ALTER COLUMN categories SET NOT NULL;
            END $$;
            """
        ).run()
    }

    func revert(on database: any Database) async throws {}
}
