# GEMINI.md — Project Context for AI Agents & Contributors

This file provides concise architectural context and guardrails for Google Gemini and other AI coding agents working on **InLive（在场）**.

## Product Principles
- **Local-First**: All live events, notes, setlists, and photos live on-device via `SharedPreferences` + local app document storage (`LocalBackupService`).
- **Bring-Your-Own WebDAV**: Cross-device sync (`WebDavSyncNotifier` in `lib/services/webdav_sync_service.dart`) communicates directly with user-configured WebDAV servers using HTTP Basic Auth (`PROPFIND`, `MKCOL`, `HEAD`, `GET`, `PUT`) with deterministic `updated_at` + deletion tombstone (`deletedIds`) merging.
- **No Central Backend / No Telemetry / No Hardcoded Secrets**: Never hardcode API keys, tokens, keystores, or proprietary cloud SDKs. Optional Mapbox tiles use `--dart-define=MAPBOX_ACCESS_TOKEN=...` and fall back automatically to Esri World Street Map / OpenStreetMap + Nominatim when unset.

## Key Modules
- `lib/services/ticket_link_parser.dart` — 5-layer global ticketing parser (30+ platforms, EN/JA/ZH/EU dates & currencies, JSON-LD, Microdata, SPA state, offline URL slug extraction). Always add unit tests in `test/ticket_link_parser_test.dart` when changing regex or platform rules.
- `lib/services/webdav_sync_service.dart` — WebDAV protocol client, bi-directional merge, and incremental `<folder>/media/` sync. Always test protocol/merge changes in `test/webdav_sync_service_test.dart`.
- `lib/core/l10n/app_localizations.dart` — 4-language UI strings (`zhHans`, `zhHant`, `en`, `ja`). Keep all new user-facing copy localized across all 4 languages.
- `lib/core/theme/app_theme.dart` — Editorial paper & ink minimalist theme (`#F7F6F2` paper background, `#18181B` ink primary).

## Verification Commands
Run before committing or opening a PR:
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test -r expanded
```
