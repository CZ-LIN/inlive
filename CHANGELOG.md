# Changelog

All notable changes to **InLive（在场）** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.2] - 2026-12-29

### Added
- **历史常选快捷填入（演出艺人 / 城市 / 场馆）**：新增与编辑演出记录页面在「演出艺人」「城市」「演出场馆」输入框右侧加入历史记录图标，点击弹出按观演频次排序的可搜索历史选择列表，支持选场馆自动联动填入城市、按当前城市置顶同城场馆，以及艺人多阵容「+ 拼接」。

## [1.2.1] - 2026-12-28

### Fixed
- **Footprint Map Tiles ("API KEY REQUIRED" Fix)**: Replaced deprecated anonymous CARTO basemap tiles (`basemaps.cartocdn.com`, which now returns an `API KEY REQUIRED` watermark) with keyless **Esri World Street Map** (globally and mainland-China accessible, WGS-84) plus automatic **OpenStreetMap** fallback, and migrated the tile cache directory (`inlive_map_tiles_v2`) so upgrading devices automatically discard stale cached error tiles.

## [1.2.0] - 2026-12-28

### Highlights
- **Licensed under GNU GPLv3**: Released under the [GNU General Public License v3.0](LICENSE) with in-app license attribution, GitHub repository shortcut, and full third-party dependency `LicensePage`.
- **Official Android Release Signing**: Signed with the permanent RSA 2048-bit release certificate (SHA-256: `2B:32:6A:CC:56:4F:32:DC:15:5A:56:30:EC:42:43:1A:C0:13:85:3A:E5:C6:E4:3A:76:29:0B:29:3C:F4:CA:FC`) for seamless in-place upgrades across all future releases.
- **Multi-Engine Ticket Parser**: Supports 30+ global ticketing platforms (Ticketmaster, Live Nation, DICE, AXS, Eventbrite, StubHub, SeatGeek, Eventim, See Tickets, Resident Advisor, Interpark, e+, Ticket Pia, Lawson Ticket, KKTIX, Damai, Maoyan, ShowStart, Bilibili, etc.) with Schema.org JSON-LD, HTML Microdata, SPA state extraction, and offline URL slug fallback.
- **Six Archive Views & Footprint Map**: Timeline, 3-Column Poster Wall, Commemorative Ticket Stubs, By Artist, Compact Grid, and Interactive Footprint World Map with dynamic Carto/OpenStreetMap & optional Mapbox attribution.
- **Commemorative Ticket Stub Generator**: Three printable/shareable paper & vinyl themes with high-resolution gallery export and system share sheet.
- **Multi-Currency Analytics & Annual Report**: Live FX API sync (`CNY / JPY / HKD / TWD / USD / EUR / GBP`), monthly trends, city footprint list, top venues/artists, and exportable career/annual summary posters.
- **Self-Hosted WebDAV Sync & Local JSON Backup**: Bi-directional merge using per-event `updated_at` and deletion tombstones (`deletedIds`), incremental poster & live photo sync under `<folder>/media/`, presets (Nutstore, Nextcloud, InfiniCLOUD, Alist/NAS), and standard `.json` import/export.
- **4-Language Localization & iOS Scaffold**: Simplified Chinese, Traditional Chinese, English, and Japanese, plus clean `android/` and `ios/` mobile project setup with custom InLive app icons.
