<p align="center">
  <img src="assets/inlive_icon_512.png" alt="InLive Icon" width="96" />
</p>

<h1 align="center">InLive（在场）</h1>

<p align="center">
  <b>A local-first concert & live-event ticket stub archiver with WebDAV sync.</b><br />
  本地优先、支持 WebDAV 多端同步的现场演出记录与票根收藏 App
</p>

<p align="center">
  <a href="https://github.com/CZ-LIN/inlive/actions/workflows/ci.yml"><img src="https://github.com/CZ-LIN/inlive/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <a href="https://github.com/CZ-LIN/inlive/releases/latest"><img src="assets/badges/release.svg" alt="Latest Release" /></a>
  <img src="assets/badges/platform.svg" alt="Platform: Android" />
  <img src="assets/badges/flutter.svg" alt="Flutter 3.x" />
  <a href="https://deepmind.google/technologies/gemini/"><img src="assets/badges/gemini.svg" alt="Built with Google Gemini" /></a>
  <a href="LICENSE"><img src="assets/badges/license.svg" alt="License: GPLv3" /></a>
</p>

---

## 📥 Download / 下载安装

前往 [GitHub Releases](https://github.com/CZ-LIN/inlive/releases/latest) 下载最新 Android 安装包：

| 安装包 / APK | 适用设备 / Target Device | 推荐程度 |
| --- | --- | --- |
| `InLive-v*-arm64-v8a.apk` | 现代 64 位 Android 手机（骁龙 / 天玑 / 麒麟 / Tensor 等） | **推荐（99% 手机）** |
| `InLive-v*-armeabi-v7a.apk` | 老旧 32 位 Android 设备 | 按需下载 |
| `InLive-v*-x86_64.apk` | 电脑 Android 模拟器（雷电 / MuMu / WSA / AVD）或 x86 设备 | 模拟器专用 |
| `InLive-v*-universal.apk` | 全架构通用包（不确定机型时可选，体积较大） | 兜底选项 |

> **Platform & Signing Note / 平台与签名说明**：
> - 官方预编译安装包目前面向 **Android**；仓库同步保留 `ios/` 工程目录供 macOS / Xcode 用户自行编译（已移除未维护的桌面与 Web 骨架目录）。
> - 所有官方 Release APK 均使用固定正式发布证书签名（SHA-256 指纹：`2B:32:6A:CC:56:4F:32:DC:15:5A:56:30:EC:42:43:1A:C0:13:85:3A:E5:C6:E4:3A:76:29:0B:29:3C:F4:CA:FC`），后续版本可直接覆盖安装升级。

---

## ✨ Features / 核心特性

- **Smart Ticket Parser（智能票务链接与口令解析）**  
  粘贴来自 30+ 平台（Ticketmaster、Live Nation、DICE、AXS、Eventbrite、StubHub、SeatGeek、Eventim、See Tickets、RA、Interpark、e+、Ticket Pia、Lawson Ticket、KKTIX、大麦、猫眼、秀动、B站会员购等）的链接、确认邮件或分享口令，自动填入演出名、艺人、开演时间、场馆、城市、座位、票价币种与海报，并在遇防爬 403 时支持离线 URL Slug 兜底解析。
- **6 Archive Views & Footprint Map（6 大展示视图与全球足迹地图）**  
  支持时间轴、三列海报墙、仿真纪念票根夹、艺人归档、双列卡片与足迹地图（默认开箱使用免 Key 的 Esri World Street Map / OpenStreetMap 瓦片与 Nominatim 地理编码；支持可选 Mapbox Token）。
- **Commemorative Ticket Stubs & Annual Wrap（仿真纪念票根与年度观演报告）**  
  内置 3 套纪念票根纸感/黑胶主题与生涯/年度观演总结长图生成器，支持一键高清保存至相册或分享。
- **Multi-Currency Analytics（多币种观演统计）**  
  支持 `CNY / JPY / HKD / TWD / USD / EUR / GBP` 实时汇率同步与自动折合，提供月度频次/消费趋势图、城市足迹榜、常去场馆与本命艺人排行。
- **WebDAV Bi-Directional Sync（WebDAV 双向云同步）**  
  直连个人 **坚果云（Nutstore）、Nextcloud、OwnCloud、InfiniCLOUD、Alist、群晖 / 威联通 NAS** 等标准 WebDAV 服务，基于 `updated_at` 与删除墓碑表实现无损双向合并，并支持海报与现场实拍照片增量同步。
- **Local JSON Backup & 4 Languages（标准 JSON 备份与四语界面）**  
  数据默认本地持久化，支持随时导出/导入标准 `.json` 备份；界面内置 **简体中文、繁體中文、English、日本語**。

---

## ☁️ WebDAV Sync Setup / WebDAV 同步配置

打开 App 底部 **同步与设置（Sync）→ WebDAV 自建云同步**：

| Provider / 服务商 | Server URL Template / 地址模板 | Notes / 说明 |
| --- | --- | --- |
| **坚果云 (Nutstore)** | `https://dav.jianguoyun.com/dav/` | 需在网页端「安全选项 → 第三方应用管理」生成**应用密码** |
| **Nextcloud** | `https://your-domain/remote.php/dav/files/USERNAME/` | 推荐使用安全设置中的 App Password |
| **InfiniCLOUD** | `https://YOUR-HOST.teracloud.jp/dav/` | 在 My Page 开启 Apps Connection 获取密码 |
| **Alist / NAS** | `https://your-nas/dav/` | 确保账号拥有读写及创建目录（`MKCOL`）权限 |

同步后将在远端目录维护 `<远端目录>/inlive_sync_v1.json`，并将本地海报与实拍照片增量同步至 `<远端目录>/media/`。

---

## 🗂️ Project Structure / 目录结构

```text
lib/
├── core/
│   ├── constants/        # App metadata, supported platforms & currencies
│   ├── l10n/             # 4-language localization (EN / JA / ZH-Hans / ZH-Hant)
│   └── theme/            # Paper & ink minimalist theme system
├── models/               # LiveEvent model with ISO currency & updatedAt
├── pages/                # Event Detail, Stats & Annual Report, WebDAV Sync, Settings
├── providers/            # Riverpod state & local persistence orchestration
├── services/             # TicketLinkParser, WebDavSyncNotifier, CurrencyService, LocalBackupService
├── ui/screens/           # HomeScreen & AddEventScreen
└── widgets/              # 6 home views, Commemorative Ticket Stub, Footprint World Map
test/
├── ticket_link_parser_test.dart
├── webdav_sync_service_test.dart
└── widget_test.dart
```

---

## 🛠️ Build & Development / 本地构建与运行

### Requirements / 环境要求
- Flutter SDK `>= 3.24` / Dart `>= 3.13`
- JDK 17（Android Gradle 构建）

### Run & Test / 运行与测试
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run
```

### Build Android APK / 构建安装包
```bash
# 按架构分包（推荐，单包约 23–25 MB）
flutter build apk --release --split-per-abi

# 通用全架构包
flutter build apk --release

# 可选：注入自己的 Mapbox Public Token 替换默认 Esri 地图瓦片
flutter build apk --release --dart-define=MAPBOX_ACCESS_TOKEN=pk.your_token_here
```

如需使用正式签名密钥，请将 `android/key.properties.example` 复制为 `android/key.properties`（已加入 `.gitignore`）并填写签名配置。

---

## 🤖 AI-Assisted Development / Vibe Coding 说明

This project was created through **Vibe Coding** (AI-assisted engineering) using **Google Gemini**, guided by human product design, architecture decisions, manual device testing, and automated CI checks (`flutter analyze` + unit/widget tests).

本项目采用 **Vibe Coding（AI 辅助编程）** 方式、基于 **Google Gemini** 模型协作开发，并结合人工产品设计、真机验证以及自动化静态分析与单元测试保障代码质量。

- Contributors using AI coding tools are welcome — see [GEMINI.md](GEMINI.md) for architecture boundaries and test commands, and please review and test all changes before opening a PR.

---

## 🤝 Contributing / 参与贡献

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md) before submitting a pull request. For security issues, see [SECURITY.md](SECURITY.md).

## 📄 License

Released under the [GNU General Public License v3.0 (GPLv3)](LICENSE).
