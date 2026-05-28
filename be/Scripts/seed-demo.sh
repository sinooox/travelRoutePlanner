#!/usr/bin/env bash
# Полноценные демо-данные:
#  - Каталог городов, POI и рёбер: миграции SeedDemoData … SeedRichCatalog (выполняются при старте API, AUTO_MIGRATE_ON_BOOT=true).
#  - Учётные записи: миграция SeedDemoAccounts (сразу после RichCatalog).
#
# Учётные данные (вход в приложение):
#   demo@travelroute.local  /  DemoPass2026!
#   admin@travelroute.local /  AdminPass2026!   (роль admin — админ-панель в iOS)
#
# Локально с Docker (из каталога be/travelRoutePlanner):
#   docker compose up -d
# Миграции и сид применяются при запуске trp-api.
#
# Повторный прогон миграций (если образ уже поднят с новой версией):
#   docker compose up -d --build trp-api
#
set -euo pipefail
printf '%s\n' "Демо-аккаунты создаёт миграция SeedDemoAccounts при старте бэкенда."
printf '%s\n' "Email / пароль см. в комментариях вверху этого скрипта."
