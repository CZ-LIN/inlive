# Contributing to InLive (在场)

Thank you for your interest in contributing to **InLive（在场）**! Bug reports, ticket parser improvements, venue/city database additions, translations, and pull requests are all welcome.

---

## Development Setup

### Prerequisites
- Flutter SDK (`stable` channel, Dart `>= 3.13`)
- Android Studio / Xcode (for mobile builds)

### Clone & Run
```bash
git clone https://github.com/CZ-LIN/inlive.git
cd inlive
flutter pub get
flutter test
flutter run
```

---

## Ways to Contribute

1. **Ticket Parser Rules (`lib/services/ticket_link_parser.dart`)**
   - Adding new regional ticketing platforms, date/time formats, seat patterns, or URL slug extractors.
   - Please include unit tests in `test/ticket_link_parser_test.dart` using anonymized ticket copy (never commit personal order numbers, emails, or real barcodes).
2. **Global Venue & City Index**
   - Add famous venues to `_famousVenueIndex` in `lib/services/ticket_link_parser.dart` and matching coordinates to `lib/widgets/world_map_footprint_view.dart`.
3. **WebDAV Compatibility (`lib/services/webdav_sync_service.dart`)**
   - Improvements for specific WebDAV servers (Nextcloud, OwnCloud, Nutstore, Alist, Synology, Koofr, etc.) with protocol tests in `test/webdav_sync_service_test.dart`.
4. **Localization (`lib/core/l10n/app_localizations.dart`)**
   - Fixing or adding translations across Simplified Chinese, Traditional Chinese, English, Japanese, or new languages.

---

## Code Quality Checklist

Before opening a pull request, please ensure:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

- Zero warnings or errors from `flutter analyze`.
- All existing and new tests pass with `flutter test`.
- Never commit API tokens, keystore files (`*.jks`, `*.keystore`), or `android/key.properties`.

---

## Commit Convention

We recommend [Conventional Commits](https://www.conventionalcommits.org/):
- `feat:` new feature or platform support
- `fix:` bug fix
- `docs:` documentation updates
- `test:` adding or improving tests
- `refactor:` code refactoring without behavior changes
- `chore:` CI, build, or tooling maintenance
