import 'scoreboard_overlay_contract.dart';

/// Wspólny interfejs odczytu parametrów sesji strumienia dla modeli P2P i YouTube API
/// bez tworzenia zależności `cm4s_core` od warstwy persistence (`cm4s_streaming`).
abstract interface class StreamConfigPayloadSource {
  int get width;
  int get height;
  int get fps;
  Map<String, dynamic> toMap({bool includeStreamKey = false});
}

/// Czysty, niezależny od Fluttera i storage model konfiguracji sesji streamingowej
/// (`cm4s_core` — bez zależności od `SharedPreferences`, `SecureStorageService`
/// ani stylów konkretnej dyscypliny).
class StreamSessionConfig implements StreamConfigPayloadSource {
  final String serverUrl;
  final String streamKey;
  final String credentialReference;
  @override
  final int width;
  @override
  final int height;
  @override
  final int fps;
  final int videoBitrateBps;
  final int audioBitrateBps;
  final double gopSeconds;
  final int audioSampleRate;
  final int audioChannels;
  final bool isAudioMuted;
  final bool isLocalProgramRecordingEnabled;
  final OverlayAnchorPosition overlayAnchor;
  final String overlayStyleId;
  final String storageRelativePath;

  const StreamSessionConfig({
    required this.serverUrl,
    this.streamKey = '',
    this.credentialReference = '',
    this.width = 1920,
    this.height = 1080,
    this.fps = 30,
    this.videoBitrateBps = 6800000,
    this.audioBitrateBps = 128000,
    this.gopSeconds = 2.0,
    this.audioSampleRate = 48000,
    this.audioChannels = 2,
    this.isAudioMuted = false,
    this.isLocalProgramRecordingEnabled = true,
    this.overlayAnchor = OverlayAnchorPosition.topLeft,
    this.overlayStyleId = 'tvProBroadcast',
    this.storageRelativePath = 'Movies/CameraMobile4Sport/mecze',
  });

  bool get isRtmps => serverUrl.trim().toLowerCase().startsWith('rtmps://');

  @override
  Map<String, dynamic> toMap({bool includeStreamKey = false}) => {
    'serverUrl': serverUrl,
    if (includeStreamKey && streamKey.isNotEmpty) 'streamKey': streamKey,
    'credentialReference': credentialReference,
    'width': width,
    'height': height,
    'fps': fps,
    'videoBitrateBps': videoBitrateBps,
    'audioBitrateBps': audioBitrateBps,
    'gopSeconds': gopSeconds,
    'audioSampleRate': audioSampleRate,
    'audioChannels': audioChannels,
    'isAudioMuted': isAudioMuted,
    'isLocalProgramRecordingEnabled': isLocalProgramRecordingEnabled,
    'overlayAnchor': overlayAnchor.name,
    'overlayStyleId': overlayStyleId,
    'storageRelativePath': storageRelativePath,
  };
}
