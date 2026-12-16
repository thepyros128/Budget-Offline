# Nihoul Taktziv (ניהול תקציב) — household budget app (Flutter, Android & Windows)

A monthly household budget and savings app, with a Hebrew (right-to-left) interface.
One codebase builds four versions: phone and PC, **synced** (Firebase) or **offline** (no connection at all).

This is the public version of the code: **no keys, no passwords, no e-mail addresses, no budget data**.
Secret files are listed in `.gitignore` and are never published.

Code version: **2.11.0**.

## Download the offline versions (free for everyone)

| What | Link |
|---|---|
| Phone, offline (APK) | https://github.com/thepyros128/Budget-Offline/releases/latest/download/NihoulTaktziv-offline.apk |
| PC, offline (Windows installer) | https://github.com/thepyros128/Budget-Offline/releases/latest/download/NihoulTaktziv-Offline-Setup.exe |

No account and no internet connection: the data stays on the device.
User guide: [English](docs/offline-guide-en.md) · [Hebrew](docs/offline-guide-he.md) · [Hebrew, PDF](docs/phone-guide-he.pdf).

## Features
- Month view: income and expenses by category, a calculator (מחשבון) to enter several purchases per category, copy to the next 1–12 months, one-click delete with undo, Excel export.
- The calculator of the groceries category (קניות) is organised by store: the list of stores with this month's total, then the purchases made in each store.
- "Move to savings" button (העברה לחיסכון) and extra tabs (savings, a purchase list with a starting amount, and tabs added by hand) that can be renamed and reordered.
- A photo or a PDF of the receipt or invoice (קבלה / חשבונית) can be attached to each row of a list tab (camera, picture file or PDF up to 5 MB), and shown full screen.
- Search bar on every page (month, calculators, tabs) and a search through all months and tabs (shop, product, description or amount); every deletion asks for confirmation first.
- Yearly summary (סיכום שנתי) and charts (monthly and yearly).
- Light / dark theme; the synced version also works without a connection and sends changes when back online.
- Offline build (phone and PC), with no login and no sync: `--dart-define=OFFLINE=true`. On first launch, the offline PC version imports the data of the previous Python desktop app (SQLite reader written in pure Dart, `lib/legacy/`).

## Before building
1. Copy `lib/config.example.dart` to `lib/config.dart`.
2. Synced version: fill in your Firebase project's Web API key and project ID, and the allowed e-mail addresses. Offline version: nothing to fill in.
3. Signed APK: create your own key (`keytool`) and a `ci/key.properties` file (`storePassword`, `keyPassword`, `keyAlias`, `storeFile`).

## Code layout
| Path | Role |
|---|---|
| `lib/store.dart` | local data (categories, amounts, purchases, tabs, stores) and the outgoing sync queue |
| `lib/sync.dart`, `lib/firestore.dart`, `lib/auth.dart` | Firestore sync (REST API) and e-mail sign-in |
| `lib/config.example.dart` | configuration template (copy to `lib/config.dart`) |
| `lib/legacy/` | one-time import from the previous desktop app (SQLite) |
| `lib/ui/` | screens, charts, theme |
| `lib/export.dart`, `lib/xlsx.dart` | Excel export |
| `ci/`, `tool/` | Android and Windows build scripts (Inno Setup installers) |
| `test/` | tests |
| `docs/` | user guides (English and Hebrew) |
