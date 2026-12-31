/// Znormalizowany punkt 2D [0.0..1.0] w czystym Darcie (zastępuje `dart:ui` `Offset` w `cm4s_core`).
class NormalizedPoint {
  final double dx;
  final double dy;

  const NormalizedPoint(this.dx, this.dy);

  Map<String, double> toJson() => {'dx': dx, 'dy': dy};

  factory NormalizedPoint.fromMap(Map<dynamic, dynamic> map) => NormalizedPoint(
    (map['dx'] as num?)?.toDouble() ?? 0.5,
    (map['dy'] as num?)?.toDouble() ?? 0.5,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NormalizedPoint && dx == other.dx && dy == other.dy;

  @override
  int get hashCode => Object.hash(dx, dy);

  @override
  String toString() => 'NormalizedPoint($dx, $dy)';
}
