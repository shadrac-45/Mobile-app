class AppConfig {
  const AppConfig._();

  /// Primary backend API URL, overridable at build time via:
  /// `--dart-define=API_BASE_URL=http://<PC_WIFI_IP>:8000`
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// Optional comma-separated extra fallback URLs injected at build time via:
  /// `--dart-define=API_FALLBACK_URLS=http://127.0.0.1:8000,http://10.0.2.2:8000`
  static const String _extraFallbackUrls = String.fromEnvironment(
    'API_FALLBACK_URLS',
    defaultValue: '',
  );

  /// Ordered unique local fallback URLs tried automatically if the primary URL
  /// cannot establish a TCP connection (never retried after an HTTP response).
  static List<String> get fallbackApiBaseUrls {
    final seen = <String>{};
    final result = <String>[];
    void add(String raw) {
      final normalized = normalizeBaseUrl(raw);
      if (normalized.isNotEmpty && seen.add(normalized)) {
        result.add(normalized);
      }
    }

    for (final entry in _extraFallbackUrls.split(',')) {
      add(entry);
    }
    add('http://127.0.0.1:8000'); // USB adb reverse
    add('http://10.0.2.2:8000'); // Android emulator
    return result;
  }

  static const bool devToolsEnabled = bool.fromEnvironment(
    'DEV_TOOLS_ENABLED',
    defaultValue: true,
  );

  /// Trims whitespace, strips trailing slashes, and prepends `http://` when no
  /// scheme was entered (e.g. `192.168.100.8:8000` -> `http://192.168.100.8:8000`).
  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return trimmed;
    }
    return 'http://$trimmed';
  }
}
