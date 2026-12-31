import 'package:cm4s_core/cm4s_core.dart';

/// Centralna konfiguracja warstwy `cm4s_streaming` wstrzykiwana przy starcie
/// przez aplikację domenową (`VolleyLive`, przyszłe `SoccerLive`).
class Cm4sStreamingOptions {
  static String _channelNamespace = 'com.goshawk.volleylive';
  static String _defaultStorageSubDirectory = 'Movies/CameraMobile4Sport/mecze';

  static String get channelNamespace => _channelNamespace;
  static String get defaultStorageSubDirectory => _defaultStorageSubDirectory;

  static String get liveStreamBridgeChannel =>
      '$_channelNamespace/live_stream_bridge';
  static String get streamEventsChannel => '$_channelNamespace/stream_events';
  static String get previewFramesChannel => '$_channelNamespace/preview_frames';
  static String get powerGuardChannel => '$_channelNamespace/power_guard';
  static String get mediaStorageChannel => '$_channelNamespace/media_storage';
  static String get shareChannel => '$_channelNamespace/share';
  static String get yuvConverterChannel => '$_channelNamespace/yuv_converter';

  /// Konfiguruje namespace kanałów platformowych, schemat OAuth PKCE, schemat
  /// parowania P2P oraz domyślny katalog zapisu nagrań wideo.
  static void configure({
    String? channelNamespace,
    String? oauthRedirectScheme,
    String? pairingScheme,
    Iterable<String> extraPairingSchemes = const ['cm4s'],
    String? defaultStorageSubDirectory,
  }) {
    if (channelNamespace != null && channelNamespace.trim().isNotEmpty) {
      _channelNamespace = channelNamespace.trim();
    }
    if (oauthRedirectScheme != null && oauthRedirectScheme.trim().isNotEmpty) {
      OAuthConfig.configure(redirectScheme: oauthRedirectScheme.trim());
    }
    if (pairingScheme != null && pairingScheme.trim().isNotEmpty) {
      PairingSchemeHelper.configure(
        scheme: pairingScheme.trim(),
        extraAcceptedSchemes: extraPairingSchemes,
      );
    }
    if (defaultStorageSubDirectory != null &&
        defaultStorageSubDirectory.trim().isNotEmpty) {
      _defaultStorageSubDirectory = defaultStorageSubDirectory.trim();
    }
  }
}
