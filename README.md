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
