import 'dart:typed_data';
import 'match_state_contract.dart';

/// Kontrakt generatora PNG nakładki tablicy wyników (odwrócenie zależności
/// `cm4s_core` / `cm4s_streaming` -> warstwa prezentacji aplikacji).
abstract interface class OverlayPngGenerator {
  Future<String?> ensureOverlayImageOnDisk({
    MatchStateContract? matchState,
    String styleId = 'tvProBroadcast',
    bool isPortrait = false,
  });

  Future<String?> saveOverlayPngToDisk({
    required MatchStateContract matchState,
    String styleId = 'tvProBroadcast',
    bool isPortrait = false,
    bool showServeIndicator = true,
    String? activeSpecialEvent,
    double pixelRatio = 2.0,
  });
}

/// Współdzielony, czysty magazyn artefaktów PNG nakładki oraz punkt rejestracji
/// generatora z warstwy prezentacji aplikacji domenowej.
class OverlayArtifactCache {
  static Uint8List? latestCapturedPngBytes;
  static String? latestOverlayImagePath;
  static OverlayPngGenerator? _generator;

  static OverlayPngGenerator? get generator => _generator;

  static void registerGenerator(OverlayPngGenerator generator) {
    _generator = generator;
  }

  static void clear() {
    latestOverlayImagePath = null;
    latestCapturedPngBytes = null;
  }

  static Future<String?> ensureOverlayImageOnDisk({
    MatchStateContract? matchState,
    String styleId = 'tvProBroadcast',
    bool isPortrait = false,
  }) async {
    final activeGenerator = _generator;
    if (activeGenerator == null) return latestOverlayImagePath;
    return activeGenerator.ensureOverlayImageOnDisk(
      matchState: matchState,
      styleId: styleId,
      isPortrait: isPortrait,
    );
  }

  static Future<String?> saveOverlayPngToDisk({
    required MatchStateContract matchState,
    String styleId = 'tvProBroadcast',
    bool isPortrait = false,
    bool showServeIndicator = true,
    String? activeSpecialEvent,
    double pixelRatio = 2.0,
  }) async {
    final activeGenerator = _generator;
    if (activeGenerator == null) return null;
    return activeGenerator.saveOverlayPngToDisk(
      matchState: matchState,
      styleId: styleId,
      isPortrait: isPortrait,
      showServeIndicator: showServeIndicator,
      activeSpecialEvent: activeSpecialEvent,
      pixelRatio: pixelRatio,
    );
  }
}
