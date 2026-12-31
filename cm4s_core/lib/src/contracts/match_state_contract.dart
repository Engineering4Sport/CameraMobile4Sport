/// Czysty kontrakt stanu meczu (`cm4s_core` — zero zależności od Fluttera).
///
/// Każda aplikacja dyscyplinowa (`VolleyLive`, przyszłe `SoccerLive`) implementuje
/// ten interfejs własnym modelem domenowym bez wycieku logiki konkretnego sportu
/// do warstwy streamingu lub transportu P2P.
abstract interface class MatchStateContract {
  String get matchId;
  String get sportId;
  String get teamA;
  String get teamB;
  int get teamAColorArgb;
  int get teamBColorArgb;
  int get primaryScoreA;
  int get primaryScoreB;
  int get periodNumber;
  String get periodLabel;
  String? get tournamentName;

  /// Serializacja specyficznych dla dyscypliny pól (np. sety, zagrywka, rotacje)
  /// do transportu P2P, osi czasu nagrania lub warstwy renderowania nakładek.
  Map<String, dynamic> toSportPayload();
}
