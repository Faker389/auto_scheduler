# Project verification

- Run static analysis with `flutter analyze`. The current codebase reports lint/info diagnostics, but there should be no `error -` or `warning -` entries.
- Run tests with `flutter test`.
- Verify platform builds with `flutter build apk --debug`, `flutter build web`, and `flutter build windows` as needed.

# Platform configuration notes

- Android Google sign-in requires an Android OAuth client in Firebase Console for the app's package and signing-certificate SHA-1, followed by replacing `android/app/google-services.json` with the regenerated file.
- Facebook sign-in requires valid Facebook app credentials and Android/iOS/web platform configuration owned by the app operator.
- Windows builds download WebView2/NuGet dependencies on the first build and can take several minutes.
