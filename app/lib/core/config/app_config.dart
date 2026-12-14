class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  static const bool devToolsEnabled = bool.fromEnvironment(
    'DEV_TOOLS_ENABLED',
    defaultValue: true,
  );
}
