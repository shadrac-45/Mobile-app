enum AppEnvironment {
  local,
  remoteDev,
  staging,
  production;

  static AppEnvironment parse(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'local' => AppEnvironment.local,
      'staging' => AppEnvironment.staging,
      'production' || 'prod' => AppEnvironment.production,
      _ => AppEnvironment.remoteDev,
    };
  }

  bool get requiresHttps =>
      this == AppEnvironment.staging || this == AppEnvironment.production;

  bool get allowsLocalLoopbackFallbacks =>
      this == AppEnvironment.local || this == AppEnvironment.remoteDev;
}

class AppConfig {
  const AppConfig._();

  /// Active deployment tier: `local`, `remote_dev`, `staging`, or `production`.
  static const String appEnvRaw = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'remote_dev',
  );

  static AppEnvironment get environment => AppEnvironment.parse(appEnvRaw);

  /// Optional external HTTPS tunnel URL for remote development across networks:
  /// `--dart-define=API_TUNNEL_URL=https://<tunnel>.trycloudflare.com`
  static const String apiTunnelUrl = String.fromEnvironment(
    'API_TUNNEL_URL',
    defaultValue: '',
  );

  /// Primary backend API URL, overridable at build time via:
  /// `--dart-define=API_BASE_URL=https://api.emberbank.example`
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  /// Optional comma-separated extra fallback URLs injected at build time via:
  /// `--dart-define=API_FALLBACK_URLS=http://127.0.0.1:8000,http://10.0.2.2:8000`
  static const String _extraFallbackUrls = String.fromEnvironment(
    'API_FALLBACK_URLS',
    defaultValue: '',
  );

  static const bool devToolsEnabled = bool.fromEnvironment(
    'DEV_TOOLS_ENABLED',
    defaultValue: true,
  );

  /// Ordered unique configured server URLs for the active environment.
  static List<String> get configuredBaseUrls {
    final env = environment;
    final seen = <String>{};
    final result = <String>[];

    void addIfValid(String raw) {
      final normalized = normalizeBaseUrl(raw);
      if (normalized.isEmpty) return;
      if (validateBaseUrlForEnvironment(normalized, env: env) != null) return;
      if (seen.add(normalized)) {
        result.add(normalized);
      }
    }

    addIfValid(apiTunnelUrl);
    addIfValid(apiBaseUrl);
    if (env.allowsLocalLoopbackFallbacks) {
      for (final fb in fallbackApiBaseUrls) {
        addIfValid(fb);
      }
    }
    return result;
  }

  /// Ordered unique local fallback URLs tried automatically in local/remote_dev
  /// if the primary endpoint cannot establish a TCP connection.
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

  /// Trims whitespace, strips trailing slashes, and prepends `http://` (or
  /// `https://` for public domains without an explicit port) when no scheme was entered.
  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return trimmed;
    }
    if (lower.endsWith('.trycloudflare.com') ||
        lower.endsWith('.ngrok-free.app') ||
        lower.endsWith('.ngrok.io')) {
      return 'https://$trimmed';
    }
    return 'http://$trimmed';
  }

  static bool isHttpsUrl(String url) =>
      normalizeBaseUrl(url).toLowerCase().startsWith('https://');

  static bool isTemporaryTunnelHost(String url) {
    final uri = Uri.tryParse(normalizeBaseUrl(url));
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host.endsWith('.trycloudflare.com') ||
        host.endsWith('.ngrok-free.app') ||
        host.endsWith('.ngrok.io');
  }

  static bool isPrivateOrLoopbackHost(String url) {
    final uri = Uri.tryParse(normalizeBaseUrl(url));
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      return true;
    }
    if (host.startsWith('10.') || host.startsWith('192.168.')) {
      return true;
    }
    final match172 = RegExp(r'^172\.(\d{1,3})\.').firstMatch(host);
    if (match172 != null) {
      final second = int.tryParse(match172.group(1)!) ?? -1;
      if (second >= 16 && second <= 31) return true;
    }
    return false;
  }

  /// Validates whether `rawUrl` is acceptable for `env` (returns null when valid,
  /// or a human-readable validation error message when rejected).
  static String? validateBaseUrlForEnvironment(
    String rawUrl, {
    AppEnvironment? env,
  }) {
    final activeEnv = env ?? environment;
    final normalized = normalizeBaseUrl(rawUrl);
    if (normalized.isEmpty) {
      return 'Server URL must not be empty.';
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      return 'Enter a valid server URL (e.g. https://api.example.com).';
    }
    if (activeEnv.requiresHttps && uri.scheme.toLowerCase() != 'https') {
      return 'HTTPS is mandatory in ${activeEnv.name} environments.';
    }
    if (activeEnv.requiresHttps && isPrivateOrLoopbackHost(normalized)) {
      return 'Private or loopback addresses are not permitted in ${activeEnv.name}.';
    }
    if (activeEnv == AppEnvironment.production &&
        isTemporaryTunnelHost(normalized)) {
      return 'Temporary development tunnel URLs are not permitted in production.';
    }
    return null;
  }
}
