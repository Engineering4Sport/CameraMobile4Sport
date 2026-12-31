/// Bezpieczna konfiguracja OAuth 2.0 + PKCE (RFC 8252) dla webowego logowania
/// Google / YouTube przez Chrome Custom Tabs (`flutter_appauth`).
///
/// Aplikacja domenowa (np. `VolleyLive`, `SoccerLive`) konfiguruje swój własny
/// [redirectScheme] (publiczny `applicationId`) przy starcie za pomocą [configure].
///
/// WAŻNE:
/// - Aplikacja mobilna NIGDY nie używa ani nie przechowuje `client_secret`.
/// - Plik `config/oauth.local.json` jest objęty `.gitignore` i nigdy nie trafia do GitHuba.
class OAuthConfig {
  static const String _rawAndroidClientId = String.fromEnvironment(
    'GOOGLE_ANDROID_CLIENT_ID',
    defaultValue: '',
  );

  static const String _rawRedirectScheme = String.fromEnvironment(
    'CM4S_OAUTH_REDIRECT_SCHEME',
    defaultValue: 'com.goshawk.volleylive.volleylive',
  );

  static const String _expectedSuffix = '.apps.googleusercontent.com';

  static String _configuredRedirectScheme = _rawRedirectScheme;

  /// Konfiguruje schemat przekierowania PKCE dla konkretnej aplikacji domenowej
  /// (np. `com.goshawk.volleylive.volleylive` lub `org.engineering4sport.soccerlive`).
  static void configure({required String redirectScheme}) {
    final clean = redirectScheme.trim();
    if (clean.isNotEmpty) {
      _configuredRedirectScheme = clean;
    }
  }

  /// Publiczna nazwa pakietu Android używana jako schemat przekierowania PKCE.
  static String get redirectScheme => _configuredRedirectScheme;

  /// Dokładny URI przekierowania dla Chrome Custom Tabs (RFC 8252).
  static String get redirectUri => '$redirectScheme:/oauth2redirect';

  /// Publiczny Android Client ID przekazany przez `--dart-define-from-file`.
  static String get androidClientId => _rawAndroidClientId.trim();

  /// Weryfikuje, czy przekazany [clientId] ma poprawny format publicznego
  /// identyfikatora Google OAuth i nie jest sekretem (`GOCSPX-`).
  static bool isValidClientId(String clientId) {
    final trimmed = clientId.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('GOCSPX-')) return false;
    if (trimmed.contains(' ') ||
        trimmed.contains('\n') ||
        trimmed.contains('\r')) {
      return false;
    }
    if (!trimmed.endsWith(_expectedSuffix)) return false;
    final prefix = trimmed.substring(
      0,
      trimmed.length - _expectedSuffix.length,
    );
    if (prefix.length < 8) return false;
    final upper = trimmed.toUpperCase();
    if (upper.contains('YOUR-') ||
        upper.contains('TWOJ-') ||
        upper.contains('PLACEHOLDER') ||
        upper.contains('REPLACE_ME')) {
      return false;
    }
    return true;
  }

  /// Czy konfiguracja OAuth została poprawnie dostarczona podczas budowania.
  static bool get isConfigured => isValidClientId(androidClientId);

  /// Zwraca komunikat wyjaśniający brak konfiguracji (bez żadnych sekretów).
  static String get missingConfigurationMessage =>
      'Brak konfiguracji OAuth (GOOGLE_ANDROID_CLIENT_ID). '
      'Utwórz lokalny plik config/oauth.local.json na podstawie config/oauth.example.json '
      'i uruchom aplikację z flagą: --dart-define-from-file=config/oauth.local.json';
}
