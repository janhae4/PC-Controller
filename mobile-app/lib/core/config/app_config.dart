class AppConfig {
  /// The app version passed at build-time via --dart-define=APP_VERSION=...
  /// Matches pubspec.yaml version during local development.
  static const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '2.0.0');

  /// Optional build number passed at build-time via --dart-define=BUILD_NUMBER=...
  static const String buildNumber = String.fromEnvironment('BUILD_NUMBER', defaultValue: '5');
}
