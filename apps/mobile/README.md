# LifeHub Mobile

Flutter client for LifeHub (Android-first, iOS-ready).

## Requirements

- Flutter `3.50.3` / Dart `3.14.3`
- Android SDK `minSdk 26` / `compileSdk 37`

## Setup & Run

```bash
flutter pub get
flutter gen-l10n
flutter run
```

## Quality Checks

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

## Build APK

```bash
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```
