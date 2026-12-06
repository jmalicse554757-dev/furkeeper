# FurKeeper

Your pet's health, always on time.

FurKeeper is an Android app that keeps your pets' vaccine, deworming and vet records and reminds you before each due date.
It also shows nearby vets and pet shops on a map, and has a care guide for first-time owners.

A CCE106 project by Joshua Malicse.

Built with help from Claude Code (Anthropic) and Codex (OpenAI) as coding assistants.

## Tech stack

- Flutter (Dart), Android only
- MVVM, following Flutter's official architecture guide
- provider, go_router, freezed + json_serializable
- Firebase on the free Spark plan: Authentication, Firestore, Cloud Messaging, Crashlytics, Hosting
- flutter_map with OpenStreetMap
- flutter_local_notifications for reminders

## Setup

You need:

- Flutter 3.47.9 (stable)
- Android Studio with the Android SDK and an emulator
- Node.js, the Firebase CLI and Java JDK 21, only if you run the Firebase emulators

For a fresh clone:

```
git clone <repo-url>
cd furkeeper/app
flutter pub get
dart run build_runner build
```

Generated files (`*.freezed.dart`, `*.g.dart`) are not in the repo. Run `dart run build_runner build` again after you change a model.

## Run

From `app/`:

```
flutter run --flavor dev -t lib/main_dev.dart
```

## Check

From `app/`:

```
flutter analyze
flutter test
```

## Release build

There is only one flavor for now: `dev` (app ID `com.joshuamalicse.furkeeper.dev`, name "FurKeeper Dev", Firebase project `furkeeper-dev`).
The owner test uses a signed `dev` release build. A `prod` flavor comes after the demo.
App Check in `dev` uses the debug provider (not enforced in Phase 1), so this build is for testing, not for the Play Store.

### 1. Make the upload key (once)

Joshua runs `keytool` himself and picks the passwords. Keep the `.jks` **outside the repo and outside OneDrive**, for example in `C:\FurKeeperKeys\`.

```
keytool -genkey -v -keystore C:\FurKeeperKeys\furkeeper-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

### 2. Make `app/android/key.properties`

This file is gitignored. Never commit it, and never keep it in OneDrive. Template (placeholders only):

```
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=upload
storeFile=C:/FurKeeperKeys/furkeeper-upload.jks
```

Use forward slashes in `storeFile`.

- No `key.properties`: release builds are signed with the debug key. CI works this way. Gradle logs a warning, but `flutter build` only shows it with `-v`, so check the signer (step 4).
- A `key.properties` with an empty or missing value, or a `storeFile` that doesn't exist: the build stops and names the key. It never prints a value.

### 3. Let Google sign-in accept the new key

Get the key's fingerprints with `keytool -list -v -keystore C:\FurKeeperKeys\furkeeper-upload.jks -alias upload`.
In the Firebase console (`furkeeper-dev` → Project settings → the Android app `com.joshuamalicse.furkeeper.dev`), add the **SHA-1** and **SHA-256**.
Without this, Google sign-in fails on the signed build.

### 4. Build

From `app/`, with the version from `pubspec.yaml`:

```
flutter build apk --release --flavor dev -t lib/main_dev.dart --obfuscate --split-debug-info=debug-info/1.0.0+1
```

The APK is at `build/app/outputs/flutter-apk/app-dev-release.apk`.
To check the signer, run `apksigner verify --print-certs` on it (from the Android SDK `build-tools`). It must show your name, not `CN=Android Debug`.

`--obfuscate` renames classes and functions, so `runtimeType` shows short names like `Ji` in release logs. Text in the app does not change.

### 5. Back up (every release)

- `furkeeper-upload.jks`: lose it and you can never update the app with the same key. Keep 2 copies off this laptop, for example a USB drive and a private cloud drive (not OneDrive).
- The two passwords: in a password manager, never in a file next to the `.jks`.
- `app/debug-info/<version>/` (gitignored): needed to read crash stack traces from that version, with `flutter symbolize -i <stack.txt> -d debug-info/<version>/app.android-arm64.symbols`.

### 6. Crashlytics symbols (every release)

Crash reports are only sent for users who turned on crash reports in Privacy & data (off by default).
They arrive obfuscated. Upload this release's symbols once so Crashlytics can read them (Joshua runs it, after `firebase login`, from `app/`):

```
firebase crashlytics:symbols:upload --app=<Firebase Android app ID> debug-info/<version>
```

The app ID is in Firebase console → Project settings → Your apps (starts with `1:`).

## Folder layout

```
furkeeper/
  app/                  Flutter app
    lib/
      app/              router, theme, dependency injection
      data/             models, repositories
      ui/               core widgets and one folder per feature
      utils/            Result and Command
    test/               unit and widget tests
  firebase/             Security Rules, indexes, emulator config
  .github/              CI workflow and Dependabot
```
