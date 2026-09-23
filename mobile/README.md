# Inaivu Mobile

The Inaivu gig-work marketplace's Flutter client (package name `ego_mobile`,
unchanged internally through the rebrand). Talks to the FastAPI
backend in `../backend/` - never directly to Supabase.

- Architecture, state management, data flow, auth flow, mode flow:
  [`../docs/flutter-architecture.md`](../docs/flutter-architecture.md)
- Environment setup, running against a local backend, Firebase setup,
  testing: [`../docs/flutter-development.md`](../docs/flutter-development.md)

```bash
flutter pub get
flutter test
flutter analyze
flutter run -d chrome   # or any connected device/simulator
```
