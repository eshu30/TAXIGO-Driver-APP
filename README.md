# taxigo

## Local Secrets Setup

This app now reads runtime keys from local-only config instead of tracked source files.

Add these values on your machine before running the app:

- Flutter: pass `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
- Android: add `MAPS_API_KEY=...` to `android/local.properties`
- iOS: copy `ios/Flutter/MapsSecrets.example.xcconfig` to `ios/Flutter/MapsSecrets.xcconfig` and set `GOOGLE_MAPS_API_KEY=...`
- Web: copy `web/google_maps_api.example.js` to `web/google_maps_api.js` and set `window.GOOGLE_MAPS_API_KEY`

Example Flutter run command:

```bash
flutter run --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_ANON_KEY=your-anon-key
```
