class PairingData {
  final String host;
  final int port;
  final String code;

  const PairingData({
    required this.host,
    required this.port,
    required this.code,
  });

  String get uri =>
      PairingSchemeHelper.buildUri(host: host, port: port, code: code);

  @override
  String toString() => 'PairingData(host: $host, port: $port, code: $code)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PairingData &&
          runtimeType == other.runtimeType &&
          host == other.host &&
          port == other.port &&
          code == other.code;

  @override
  int get hashCode => Object.hash(host, port, code);
}

/// Narzędzie pomocnicze dla schematu parowania P2P (`<scheme>://<HOST_IP>:<PORT>/<CODE>`).
/// Domyślny schemat można skonfigurować per aplikacja domenowa (np. `volleylive`, `soccerlive`, `cm4s`).
class PairingSchemeHelper {
  static String _defaultScheme = 'volleylive';
  static Set<String> _acceptedSchemes = {'cm4s', 'volleylive'};

  static String get defaultScheme => _defaultScheme;
  static Set<String> get acceptedSchemes => Set.unmodifiable(_acceptedSchemes);

  static const int defaultPort = 8080;
  static const String fallbackHost = '127.0.0.1';

  /// Konfiguruje domyślny schemat URI oraz dodatkowe akceptowane schematy parowania.
  static void configure({
    required String scheme,
    Iterable<String> extraAcceptedSchemes = const ['cm4s'],
  }) {
    final clean = scheme.trim().toLowerCase();
    if (clean.isEmpty) return;
    _defaultScheme = clean;
    _acceptedSchemes = {
      clean,
      ...extraAcceptedSchemes.map((s) => s.trim().toLowerCase()),
    }..removeWhere((s) => s.isEmpty);
  }

  /// Tworzy pełny URI parowania w formacie: `<scheme>://<HOST_IP>:<PORT>/<PAIRING_CODE>`
  static String buildUri({
    required String host,
    int port = defaultPort,
    required String code,
    String? scheme,
  }) {
    final activeScheme = (scheme?.trim().isNotEmpty == true)
        ? scheme!.trim().toLowerCase()
        : _defaultScheme;
    final sanitizedHost = host.trim();
    final sanitizedCode = code.trim();
    return '$activeScheme://$sanitizedHost:$port/$sanitizedCode';
  }

  /// Wyodrębnia dane parowania z odczytanego kodu QR lub tekstu.
  static PairingData? parse(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri != null && _acceptedSchemes.contains(uri.scheme.toLowerCase())) {
      final host = uri.host.trim();
      final port = uri.hasPort ? uri.port : defaultPort;
      final pathSegments =
          uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();

      if (pathSegments.isNotEmpty) {
        final code = pathSegments.first.trim();
        if (host.isNotEmpty && code.isNotEmpty) {
          return PairingData(host: host, port: port, code: code);
        }
      }

      // Przypadek: <scheme>://VL-8492 (gdzie PIN trafił w uri.host)
      if (host.isNotEmpty && pathSegments.isEmpty) {
        final prefix = '${uri.scheme}://';
        final rawHost = trimmed
            .substring(prefix.length)
            .split('/')
            .first
            .split(':')
            .first
            .trim();
        return PairingData(
          host: fallbackHost,
          port: defaultPort,
          code: rawHost,
        );
      }
    }

    // Obsługa zwykłego wpisu tekstowego / samego kodu PIN
    final plainCode = trimmed.toUpperCase();
    if (plainCode.isNotEmpty) {
      return PairingData(
        host: fallbackHost,
        port: defaultPort,
        code: plainCode,
      );
    }

    return null;
  }
}
