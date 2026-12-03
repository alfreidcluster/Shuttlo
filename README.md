# Shuttlo

**Shuttlo** is an offline-first badminton hall (*GOR Badminton*) management app built with Flutter, Riverpod, and SQLite. It runs natively as an **Android APK** and as a **100% offline-capable Progressive Web App (PWA)** optimized for **iOS Safari ("Add to Home Screen")**.

> Note: The in-app user interface is localized in Indonesian (`id_ID`).

## Features

- **Beranda (Home Dashboard)**
  - Real-time court occupancy strip showing live court status (`Dipakai`, `Kosong`, and upcoming slot times) refreshed every minute and on app resume.
  - Monthly income summary card with a direct shortcut to **Kas**.
  - Today's booking list with live `Main` / `Selesai` indicators and payment status badges.
- **Jadwal (Court Schedule & Bookings)**
  - Per-court schedule grid respecting configurable operating hours and active courts (2 courts seeded by default on fresh install).
  - Double-booking conflict validation, DP (down payment) and remaining balance tracking, and quick settlement actions.
  - One-tap WhatsApp receipt and direct customer chat via `url_launcher`.
- **Kas (Cashflow & Expenses)**
  - Monthly net cashflow overview (`Kas Bersih Bulan Ini`), revenue vs. expenses breakdown, and an interactive 7-day paired bar chart.
  - Expense logging and management by category.
- **Lainnya (Settings, Customers & Backup)**
  - **Pengaturan GOR:** Configure hall profile & receipt payment notes, default hourly rate, courts (add, rename, custom hourly rate, active toggle), and operating hours.
  - **Pelanggan:** Searchable customer directory with quick add/edit modals.
  - **Cadangkan & Pulihkan Data:** Export, share, or restore full database snapshots as `.json` files (`shuttlo-backup-YYYYMMDD-HHmm.json`) across Android and Web, plus full data reset.

## Tech Stack & Architecture

- **Framework:** Flutter (Dart SDK `^3.14.0`)
- **State Management:** `flutter_riverpod` (`^3.5.0`)
- **Database:**
  - **Android:** `sqflite` (`shuttlo.db`, schema v2)
  - **Web / PWA:** `sqflite_common_ffi_web` backed by IndexedDB with locally bundled `web/sqlite3.wasm` and `web/sqflite_sw.js`
- **Offline Web & PWA Support:**
  - Bundled `Inter` and `PlusJakartaSans` `.ttf` fonts in `assets/google_fonts/` with runtime fetching disabled (`GoogleFonts.config.allowRuntimeFetching = false`).
  - Local CanvasKit (`--no-web-resources-cdn`) and content-hashed build assets (`--web-content-hash`).
  - Custom offline-first Service Worker (`web/sw.js`) and bootstrap (`web/flutter_bootstrap.js`), plus iOS standalone metadata and opaque `#145C3E` icons in `web/index.html` and `web/manifest.json`.
  - Centered `430px` mobile shell on wide desktop/tablet viewports (`> 500px`).

## Project Structure

```text
.
├── .github/workflows/
│   └── deploy-pwa.yml          # GitHub Pages build & deploy workflow
├── assets/
│   ├── google_fonts/           # Bundled Inter & PlusJakartaSans font files
│   └── icon/shuttlo_icon.png   # App launcher & PWA source icon
├── lib/
│   ├── app.dart                # MaterialApp theme & responsive 430px web shell
│   ├── main.dart               # App entrypoint & offline font/locale setup
│   ├── core/
│   │   ├── theme/              # Colors, typography, and Material theme
│   │   ├── utils/              # Currency/date/phone formatters, WhatsApp & platform file helpers
│   │   └── widgets/            # Bento cards, status badges, pill buttons, cashflow chart
│   ├── data/
│   │   ├── database/           # AppDatabase schema, migrations, and default seeding
│   │   ├── models/             # Court, Booking, Customer, Expense models
│   │   └── repositories/       # Booking, Customer, Expense, and JSON Backup repositories
│   ├── features/
│   │   ├── shell/              # 4-tab MainShell & contextual + Booking FAB
│   │   ├── home/               # Beranda dashboard & real-time court strip
│   │   ├── schedule/           # Jadwal screen, booking form & receipt detail sheets
│   │   ├── finance/            # Kas screen & expense form sheet
│   │   └── more/               # GOR settings, customer directory & backup/restore
│   └── providers/              # Riverpod providers (clock, bookings, finance, customers, DB)
├── test/                       # Unit and widget/flow tests
└── web/                        # PWA manifest, iOS meta tags, icons, sw.js & SQLite WASM assets
```

## Getting Started

### Prerequisites

- Flutter SDK (tested with Dart `^3.14.0` / Flutter `3.50.1`)
- Android SDK / JDK 17 (for building Android APKs)

### Install Dependencies

```bash
flutter pub get
```

If you need to regenerate the local SQLite Web Worker and WASM files in `web/`:

```bash
dart run sqflite_common_ffi_web:setup
```

### Run & Verify

```bash
flutter analyze
flutter test
```

## Building

### Android APK

```bash
flutter build apk --release
```

Output APK: `build/app/outputs/flutter-apk/app-release.apk`

> Note: Release builds use `android/key.properties` if present; otherwise `android/app/build.gradle.kts` falls back to debug signing.

### Offline PWA (Web)

```bash
flutter build web --release --no-web-resources-cdn --web-content-hash
```

For GitHub Pages or subpath hosting, specify `--base-href`:

```bash
flutter build web --release --no-web-resources-cdn --web-content-hash --base-href "/Shuttlo/"
```

## Deployment & iOS Installation

Pushes to `main` (or manual workflow runs) trigger [`.github/workflows/deploy-pwa.yml`](.github/workflows/deploy-pwa.yml), which runs `flutter analyze`, `flutter test`, builds the offline-first web bundle, and deploys `build/web` to **GitHub Pages**.

To install on an iPhone/iPad:
1. Open the hosted HTTPS URL in **Safari**.
2. Tap **Share** → **Add to Home Screen**.
3. Launch **Shuttlo** from the Home Screen; once loaded, it works offline using IndexedDB and the local Service Worker cache.
