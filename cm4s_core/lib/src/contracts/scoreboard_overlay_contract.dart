/// Siatka 6 pozycji kotwiczenia tablicy wyników wewnątrz aktywnego kadru meczu.
/// Czysty Dart (`cm4s_core` — brak importów `package:flutter/*`).
enum OverlayAnchorPosition {
  topLeft,
  topCenter,
  topRight,
  bottomLeft,
  bottomCenter,
  bottomRight;

  static const double safeMarginX =
      0.025; // Broadcast Safe Margin X: 2.5% szerokości wideo
  static const double safeMarginY =
      0.035; // Broadcast Safe Margin Y: 3.5% wysokości wideo

  /// Zwraca znormalizowane współrzędne (normX, normY) lewego górnego rogu tablicy
  /// w przestrzeni kadru [0.0, 1.0].
  ({double normX, double normY}) getNormalizedTopLeft({
    required double widgetWidthNorm,
    required double widgetHeightNorm,
  }) {
    final double x;
    final double y;
    switch (this) {
      case OverlayAnchorPosition.topLeft:
        x = safeMarginX;
        y = safeMarginY;
      case OverlayAnchorPosition.topCenter:
        x = (1.0 - widgetWidthNorm) / 2.0;
        y = safeMarginY;
      case OverlayAnchorPosition.topRight:
        x = 1.0 - safeMarginX - widgetWidthNorm;
        y = safeMarginY;
      case OverlayAnchorPosition.bottomLeft:
        x = safeMarginX;
        y = 1.0 - safeMarginY - widgetHeightNorm;
      case OverlayAnchorPosition.bottomCenter:
        x = (1.0 - widgetWidthNorm) / 2.0;
        y = 1.0 - safeMarginY - widgetHeightNorm;
      case OverlayAnchorPosition.bottomRight:
        x = 1.0 - safeMarginX - widgetWidthNorm;
        y = 1.0 - safeMarginY - widgetHeightNorm;
    }
    return (normX: x, normY: y);
  }

  String get label {
    switch (this) {
      case OverlayAnchorPosition.topLeft:
        return 'Góra Lewa';
      case OverlayAnchorPosition.topCenter:
        return 'Góra Środek';
      case OverlayAnchorPosition.topRight:
        return 'Góra Prawa';
      case OverlayAnchorPosition.bottomLeft:
        return 'Dół Lewa';
      case OverlayAnchorPosition.bottomCenter:
        return 'Dół Środek';
      case OverlayAnchorPosition.bottomRight:
        return 'Dół Prawa';
    }
  }

  static OverlayAnchorPosition fromName(String? name) {
    if (name == null) return OverlayAnchorPosition.topLeft;
    return OverlayAnchorPosition.values.firstWhere(
      (e) => e.name == name,
      orElse: () => OverlayAnchorPosition.topLeft,
    );
  }
}

/// Alias wstecznej zgodności dla aplikacji domenowych.
typedef ScoreboardAnchorPosition = OverlayAnchorPosition;

/// Czysty kontrakt stanu nakładki tablicy wyników przekazywanej do silnika streamingu
/// (`cm4s_core` -> konsumowany przez `cm4s_streaming`).
abstract interface class ScoreboardOverlayContract {
  OverlayAnchorPosition get anchor;
  String get styleId;
  bool get isVisible;
  double get scale;
  String get matchClock;
  bool get showMatchClock;

  /// Mapowanie stanu nakładki do payloadu natywnego kanału / OpenGL renderera.
  Map<String, dynamic> toNativeOverlayMap();
}
