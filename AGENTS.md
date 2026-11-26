# Oxen Energies — Client App

Flutter client-management app for **Oxen Energies** (Jamnagar). Separate repo
from Global Solar 2.0; do not mix histories.

## Firebase

- Project `oxen-energies-app`, Firestore `(default)` in `asia-south1`.
- Android package `com.oxenenergies.clientapp`.
- Rules live in `firestore.rules` (allowlist: `oxenenergies@gmail.com`).
  Deploy with `firebase deploy --only firestore:rules --project oxen-energies-app`.

## Building

**Always build release APKs with the helper script, not bare `flutter build apk`:**

```powershell
.\scripts\build_release.ps1            # arm64 APK (default, ~40 MB)
.\scripts\build_release.ps1 -Emulator  # x86_64 for an emulator
.\scripts\build_release.ps1 -AllAbis   # all 3 ABIs (legacy, ~82 MB)
.\scripts\build_release.ps1 -AppBundle # AAB for Play Store
```

Why: `flutter build apk --release` compiles Dart AOT separately for
`arm64-v8a`, `armeabi-v7a` and `x86_64`. Restricting to `android-arm64` roughly
halves both build time and APK size (145 s → ~70 s, 82 MB → ~40 MB).

Do **not** try to pin ABIs via `ndk.abiFilters` in `android/app/build.gradle.kts`
— the Flutter Gradle plugin clears it and rebuilds it from `-Ptarget-platform`.

`android/gradle.properties` enables the daemon, parallel builds and the build
cache. Keep those on; turning them off makes every rebuild pay full Gradle
startup (~40–60 s).

## Quotation documents

| Client type | Builder | Pages |
|---|---|---|
| Residential (`individual`) | `QuotationHtml` + `assets/templates/quotation.html` / `quotation_gu.html` | 7 |
| Industrial (`business`) | `IndustrialQuotationHtml` + `assets/templates/industrial_quotation.html` | 10 |

Both emit a standalone HTML string used for the in-app WebView preview and for
the HTML→PDF export (`Printing` / `HtmlToPdf`).

Templates use `{{TOKEN}}` placeholders. When adding a token, map it in the
matching builder **and** substitute longest keys first — otherwise
`{{LOGO}}` matches inside `{{LOGO_WHITE}}` and leaves a stray brace.

Packages are **GST-inclusive**; pricing is centralised in
`lib/core/oxen_pricing.dart` (residential) and `lib/core/industrial_pricing.dart`
(industrial). The industrial engine is validated against the client's
`CR3 REPORT.xlsx` / ATUL 180 kW sample by `test/industrial_pricing_test.dart`.

## Testing

```powershell
flutter analyze lib
flutter test
```

Tests cover the pricing engines, both quotation builders (page count, no
unresolved tokens, no NaN), and residential regressions. Note: base64 font
payloads can contain the literal string `NaN` — strip `data:` blobs before
asserting on rendered text.

## Conventions

- Products/prices come from Firestore `packages` (seeded from
  `lib/core/default_packages.dart`, which mirrors the client's price list).
  Bump `kPackageSchema` when the defaults change so seeded docs refresh.
- Never hard-code a value that the client may change: pass it through
  `IndustrialInputs` / `EstimateModel` and expose it in the form.
