# FocusBloom Flutter App

This directory contains the Flutter Android application for FocusBloom.

The app is structured by feature modules under `lib/features` and shared
cross-feature code under `lib/shared`.

## Common Commands

Install dependencies:

```bash
flutter pub get
```

Run in debug mode:

```bash
flutter run
```

Run tests:

```bash
flutter test
```

Build release APK:

```bash
flutter build apk --release
```

Build release AAB:

```bash
flutter build appbundle --release
```

## Notes

- Version is managed in `pubspec.yaml`.
- Android signing uses `android/key.properties` when present.
- Signing files and keystores must stay out of Git.
- App assets are under `assets/branding` and `assets/avatars`.

