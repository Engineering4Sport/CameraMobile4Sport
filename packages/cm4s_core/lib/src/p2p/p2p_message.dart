import 'dart:convert';
import '../contracts/scoreboard_overlay_contract.dart';
import '../contracts/stream_session_config.dart';
import '../models/camera_config.dart';

/// Typy komunikatów protokołu P2P (`cm4s_core` — niezależny od konkretnej dyscypliny).
enum P2PMessageType {
  scoreUpdate,
  cameraControl,
  recorderControl,
  updateCameraConfig,
  commandRecording,
  updateStreamConfig,
  commandStream,
  updateOverlayConfig,
  phoneAStatusSync,
  heartbeat,
  heartbeatAck,
  syncState,
  sessionStateSync,
  sessionClosed,
  cameraConnected,
  streamStarted,
  streamStopped,
  sdpOffer,
  sdpAnswer,
  iceCandidate,
  customCommand;

  String toJson() => name;

  static P2PMessageType fromJson(String value) {
    return P2PMessageType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => P2PMessageType.customCommand,
    );
  }
}

/// Niezmienny uniwersalny model komunikatu P2P.
class P2PMessage {
  final String id;
  final P2PMessageType type;
  final String senderRole;
  final int timestamp;
  final Map<String, dynamic> payload;

  const P2PMessage({
    required this.id,
    required this.type,
    required this.senderRole,
    required this.timestamp,
    required this.payload,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': type.toJson(),
      'senderRole': senderRole,
      'timestamp': timestamp,
      'payload': payload,
    };
  }

  factory P2PMessage.fromMap(Map<String, dynamic> map) {
    return P2PMessage(
      id: map['id'] as String? ?? '',
      type: P2PMessageType.fromJson(map['type'] as String? ?? ''),
      senderRole: map['senderRole'] as String? ?? 'unknown',
      timestamp:
          map['timestamp'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      payload: Map<String, dynamic>.from(map['payload'] as Map? ?? {}),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory P2PMessage.fromJson(String source) =>
      P2PMessage.fromMap(jsonDecode(source) as Map<String, dynamic>);

  factory P2PMessage.scoreUpdate({
    required String senderRole,
    required ScoreUpdatePayload scorePayload,
  }) {
    return P2PMessage(
      id: 'score_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.scoreUpdate,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: scorePayload.toMap(),
    );
  }

  factory P2PMessage.cameraControl({
    required String senderRole,
    required CameraControlPayload cameraPayload,
  }) {
    return P2PMessage(
      id: 'cam_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.cameraControl,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: cameraPayload.toMap(),
    );
  }

  factory P2PMessage.recorderControl({
    required String senderRole,
    required bool isRecording,
    String? matchId,
  }) {
    return P2PMessage(
      id: 'rec_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.recorderControl,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {'isRecording': isRecording, 'matchId': matchId},
    );
  }

  factory P2PMessage.heartbeat({
    required String senderRole,
    int? batteryLevel,
    String? thermalState,
  }) {
    return P2PMessage(
      id: 'hb_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.heartbeat,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'clientTimestamp': DateTime.now().millisecondsSinceEpoch,
        'batteryLevel': batteryLevel,
        'thermalState': thermalState,
      },
    );
  }

  factory P2PMessage.syncState({
    required String senderRole,
    required Map<String, dynamic> state,
  }) {
    return P2PMessage(
      id: 'sync_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.syncState,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: state,
    );
  }

  factory P2PMessage.cameraConnected({
    required String senderRole,
    required String deviceName,
    Map<String, dynamic>? metadata,
  }) {
    return P2PMessage(
      id: 'cam_conn_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.cameraConnected,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'deviceName': deviceName,
        'status': 'connected',
        if (metadata != null) ...metadata,
      },
    );
  }

  factory P2PMessage.streamStarted({
    required String senderRole,
    required String deviceName,
    int? width,
    int? height,
    int? fps,
  }) {
    return P2PMessage(
      id: 'stream_start_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.streamStarted,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'deviceName': deviceName,
        'status': 'streaming',
        'width': ?width,
        'height': ?height,
        'fps': ?fps,
      },
    );
  }

  factory P2PMessage.streamStopped({
    required String senderRole,
    String? reason,
  }) {
    return P2PMessage(
      id: 'stream_stop_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.streamStopped,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {'status': 'stopped', 'reason': ?reason},
    );
  }

  factory P2PMessage.sdpOffer({
    required String senderRole,
    required String sdp,
  }) {
    return P2PMessage(
      id: 'sdp_offer_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.sdpOffer,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {'sdp': sdp, 'type': 'offer'},
    );
  }

  factory P2PMessage.sdpAnswer({
    required String senderRole,
    required String sdp,
  }) {
    return P2PMessage(
      id: 'sdp_answer_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.sdpAnswer,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {'sdp': sdp, 'type': 'answer'},
    );
  }

  factory P2PMessage.iceCandidate({
    required String senderRole,
    required String candidate,
    required String? sdpMid,
    required int? sdpMLineIndex,
  }) {
    return P2PMessage(
      id: 'ice_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.iceCandidate,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'candidate': candidate,
        'sdpMid': sdpMid,
        'sdpMLineIndex': sdpMLineIndex,
      },
    );
  }

  factory P2PMessage.updateCameraConfig({
    required String senderRole,
    required CameraConfig config,
    bool switchLensDirection = false,
    bool switchCameraLensDirection = false,
    bool? torchOn,
  }) {
    final map = config.toJson();
    if (switchLensDirection || switchCameraLensDirection) {
      map['switchLensDirection'] = true;
      map['switchCameraLensDirection'] = true;
    }
    if (torchOn != null) map['torchOn'] = torchOn;
    return P2PMessage(
      id: 'cam_cfg_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.updateCameraConfig,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: map,
    );
  }

  factory P2PMessage.commandRecording({
    required String senderRole,
    required String action,
    String? recordingType,
    String? storageFolder,
    CameraConfig? cameraConfig,
  }) {
    return P2PMessage(
      id: 'cmd_rec_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.commandRecording,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'action': action,
        'isRecording': action == 'start',
        'recordingType': ?recordingType,
        'storageFolder': ?storageFolder,
        if (cameraConfig != null) 'cameraConfig': cameraConfig.toJson(),
      },
    );
  }

  factory P2PMessage.updateStreamConfig({
    required String senderRole,
    required StreamConfigPayloadSource config,
  }) {
    return P2PMessage(
      id: 'stream_cfg_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.updateStreamConfig,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: config.toMap(includeStreamKey: true),
    );
  }

  factory P2PMessage.commandStream({
    required String senderRole,
    required String action,
    StreamConfigPayloadSource? config,
  }) {
    return P2PMessage(
      id: 'cmd_stream_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.commandStream,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'action': action,
        'isStreaming': action == 'start',
        if (config != null) 'config': config.toMap(includeStreamKey: true),
      },
    );
  }

  factory P2PMessage.updateOverlayConfig({
    required String senderRole,
    required ScoreboardOverlayContract overlayState,
    bool? useThreeLetterAcronyms,
    bool? showServeIndicator,
    bool? showTimeoutCountdown,
  }) {
    final map = Map<String, dynamic>.from(overlayState.toNativeOverlayMap());
    if (useThreeLetterAcronyms != null) {
      map['useThreeLetterAcronyms'] = useThreeLetterAcronyms;
    }
    if (showServeIndicator != null) {
      map['showServeIndicator'] = showServeIndicator;
    }
    if (showTimeoutCountdown != null) {
      map['showTimeoutCountdown'] = showTimeoutCountdown;
    }
    return P2PMessage(
      id: 'ovl_cfg_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.updateOverlayConfig,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: map,
    );
  }

  factory P2PMessage.phoneAStatusSync({
    required String senderRole,
    required PhoneAStatusSyncPayload statusPayload,
  }) {
    return P2PMessage(
      id: 'status_sync_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.phoneAStatusSync,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: statusPayload.toMap(),
    );
  }

  /// Dwukierunkowa pełna migawka stanu sesji i konfiguracji (bez jawnego `streamKey`).
  factory P2PMessage.sessionStateSync({
    required String senderRole,
    required Map<String, dynamic> snapshot,
    bool isReply = false,
  }) {
    final sanitized = _stripSensitiveKeys(snapshot);
    sanitized['isReply'] = isReply;
    return P2PMessage(
      id: 'sess_sync_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.sessionStateSync,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: sanitized,
    );
  }

  /// Jawne zamknięcie sesji Dual przez telefon sterujący (blokuje auto-reconnect po obu stronach).
  factory P2PMessage.sessionClosed({
    required String senderRole,
    required String sessionId,
    bool terminatedByController = true,
    String? reason,
  }) {
    return P2PMessage(
      id: 'sess_closed_${DateTime.now().millisecondsSinceEpoch}',
      type: P2PMessageType.sessionClosed,
      senderRole: senderRole,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      payload: {
        'sessionId': sessionId,
        'terminatedByController': terminatedByController,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  }

  static Map<String, dynamic> _stripSensitiveKeys(Map<String, dynamic> input) {
    final out = <String, dynamic>{};
    for (final entry in input.entries) {
      final lower = entry.key.toLowerCase();
      if (lower == 'streamkey' ||
          lower.contains('stream_key') ||
          lower.contains('accesstoken') ||
          lower.contains('refreshtoken') ||
          lower.contains('clientsecret')) {
        continue;
      }
      final val = entry.value;
      if (val is Map) {
        out[entry.key] = _stripSensitiveKeys(Map<String, dynamic>.from(val));
      } else {
        out[entry.key] = val;
      }
    }
    return out;
  }
}

/// DTO ładunku stanu wyniku meczu w P2P.
/// Wspiera zarówno ustandaryzowane pola (`pointsA/B`, `setNumber`, `setsA/B`),
/// jak i rozszerzalną mapę [sportPayload] dla innych dyscyplin.
class ScoreUpdatePayload {
  final int pointsA;
  final int pointsB;
  final int setsA;
  final int setsB;
  final String teamA;
  final String teamB;
  final String? teamAShort;
  final String? teamBShort;
  final String servingTeam;
  final int setNumber;
  final int timeoutsA;
  final int timeoutsB;
  final bool isMatchFinished;
  final int? matchElapsedSeconds;
  final bool? isMatchTimerRunning;
  final String? matchClock;
  final String? sportId;
  final Map<String, dynamic>? sportPayload;

  const ScoreUpdatePayload({
    required this.pointsA,
    required this.pointsB,
    this.setsA = 0,
    this.setsB = 0,
    required this.teamA,
    required this.teamB,
    this.teamAShort,
    this.teamBShort,
    this.servingTeam = 'NONE',
    required this.setNumber,
    this.timeoutsA = 0,
    this.timeoutsB = 0,
    this.isMatchFinished = false,
    this.matchElapsedSeconds,
    this.isMatchTimerRunning,
    this.matchClock,
    this.sportId,
    this.sportPayload,
  });

  Map<String, dynamic> toMap() {
    return {
      'pointsA': pointsA,
      'pointsB': pointsB,
      'setsA': setsA,
      'setsB': setsB,
      'teamA': teamA,
      'teamB': teamB,
      'teamAShort': teamAShort,
      'teamBShort': teamBShort,
      'servingTeam': servingTeam,
      'setNumber': setNumber,
      'timeoutsA': timeoutsA,
      'timeoutsB': timeoutsB,
      'isMatchFinished': isMatchFinished,
      if (matchElapsedSeconds != null)
        'matchElapsedSeconds': matchElapsedSeconds,
      if (isMatchTimerRunning != null)
        'isMatchTimerRunning': isMatchTimerRunning,
      if (matchClock != null) 'matchClock': matchClock,
      if (sportId != null) 'sportId': sportId,
      if (sportPayload != null) 'sportPayload': sportPayload,
    };
  }

  factory ScoreUpdatePayload.fromMap(Map<String, dynamic> map) {
    return ScoreUpdatePayload(
      pointsA: map['pointsA'] as int? ?? 0,
      pointsB: map['pointsB'] as int? ?? 0,
      setsA: map['setsA'] as int? ?? 0,
      setsB: map['setsB'] as int? ?? 0,
      teamA: map['teamA'] as String? ?? 'DRUŻYNA A',
      teamB: map['teamB'] as String? ?? 'DRUŻYNA B',
      teamAShort: map['teamAShort'] as String?,
      teamBShort: map['teamBShort'] as String?,
      servingTeam: map['servingTeam'] as String? ?? 'A',
      setNumber: map['setNumber'] as int? ?? 1,
      timeoutsA: map['timeoutsA'] as int? ?? 0,
      timeoutsB: map['timeoutsB'] as int? ?? 0,
      isMatchFinished: map['isMatchFinished'] as bool? ?? false,
      matchElapsedSeconds: (map['matchElapsedSeconds'] as num?)?.toInt(),
      isMatchTimerRunning: map['isMatchTimerRunning'] as bool?,
      matchClock: map['matchClock'] as String?,
      sportId: map['sportId'] as String?,
      sportPayload: map['sportPayload'] is Map
          ? Map<String, dynamic>.from(map['sportPayload'] as Map)
          : null,
    );
  }
}

/// DTO ładunku sterowania kamerą.
class CameraControlPayload {
  final double? zoomLevel;
  final bool? flashOn;
  final bool? lockAeAf;
  final double? exposureCompensation;
  final String? resolution;
  final int? fps;
  final bool? isAudioMuted;

  const CameraControlPayload({
    this.zoomLevel,
    this.flashOn,
    this.lockAeAf,
    this.exposureCompensation,
    this.resolution,
    this.fps,
    this.isAudioMuted,
  });

  Map<String, dynamic> toMap() {
    return {
      if (zoomLevel != null) 'zoomLevel': zoomLevel,
      if (flashOn != null) 'flashOn': flashOn,
      if (lockAeAf != null) 'lockAeAf': lockAeAf,
      if (exposureCompensation != null)
        'exposureCompensation': exposureCompensation,
      if (resolution != null) 'resolution': resolution,
      if (fps != null) 'fps': fps,
      if (isAudioMuted != null) 'isAudioMuted': isAudioMuted,
    };
  }

  factory CameraControlPayload.fromMap(Map<String, dynamic> map) {
    return CameraControlPayload(
      zoomLevel: (map['zoomLevel'] as num?)?.toDouble(),
      flashOn: map['flashOn'] as bool?,
      lockAeAf: map['lockAeAf'] as bool?,
      exposureCompensation: (map['exposureCompensation'] as num?)?.toDouble(),
      resolution: map['resolution'] as String?,
      fps: map['fps'] as int?,
      isAudioMuted: map['isAudioMuted'] as bool?,
    );
  }
}

/// DTO zwrotnej synchronizacji statusu Phone A (Kamera) -> Phone B (Kontroler).
class PhoneAStatusSyncPayload {
  final bool isRecording;
  final bool isStreaming;
  final int recordingDurationSeconds;
  final int streamBitrateKbps;
  final int streamFps;
  final bool isOverlayVisible;
  final String? errorMessage;
  final int batteryLevel;
  final String streamingState;
  final String? serverUrl;
  final String? presetId;
  final int? streamWidth;
  final int? streamHeight;
  final bool? isAudioMuted;
  final bool? isLocalProgramRecordingEnabled;
  final bool hasStreamKey;
  final String? maskedStreamKey;
  final String? streamKey;
  final double? zoom;
  final double? minZoomLevel;
  final double? maxZoomLevel;
  final bool? hasUltraWide;

  const PhoneAStatusSyncPayload({
    required this.isRecording,
    required this.isStreaming,
    this.recordingDurationSeconds = 0,
    this.streamBitrateKbps = 0,
    this.streamFps = 30,
    this.isOverlayVisible = true,
    this.errorMessage,
    this.batteryLevel = 85,
    this.streamingState = 'idle',
    this.serverUrl,
    this.presetId,
    this.streamWidth,
    this.streamHeight,
    this.isAudioMuted,
    this.isLocalProgramRecordingEnabled,
    this.hasStreamKey = false,
    this.maskedStreamKey,
    this.streamKey,
    this.zoom,
    this.minZoomLevel,
    this.maxZoomLevel,
    this.hasUltraWide,
  });

  Map<String, dynamic> toMap() => {
    'isRecording': isRecording,
    'isStreaming': isStreaming,
    'recordingDuration': recordingDurationSeconds,
    'streamBitrate': streamBitrateKbps,
    'streamFps': streamFps,
    'isOverlayVisible': isOverlayVisible,
    if (errorMessage != null) 'errorMessage': errorMessage,
    'batteryLevel': batteryLevel,
    'streamingState': streamingState,
    if (serverUrl != null) 'serverUrl': serverUrl,
    if (presetId != null) 'presetId': presetId,
    if (streamWidth != null) 'streamWidth': streamWidth,
    if (streamHeight != null) 'streamHeight': streamHeight,
    if (isAudioMuted != null) 'isAudioMuted': isAudioMuted,
    if (isLocalProgramRecordingEnabled != null)
      'isLocalProgramRecordingEnabled': isLocalProgramRecordingEnabled,
    'hasStreamKey': hasStreamKey,
    if (maskedStreamKey != null) 'maskedStreamKey': maskedStreamKey,
    // SEC-1: Nigdy nie odsyłaj jawnego klucza strumienia w pakietach statusu P2P.
    if (zoom != null) 'zoom': zoom,
    if (minZoomLevel != null) 'minZoomLevel': minZoomLevel,
    if (maxZoomLevel != null) 'maxZoomLevel': maxZoomLevel,
    if (hasUltraWide != null) 'hasUltraWide': hasUltraWide,
  };

  factory PhoneAStatusSyncPayload.fromMap(Map<String, dynamic> map) {
    return PhoneAStatusSyncPayload(
      isRecording: map['isRecording'] as bool? ?? false,
      isStreaming: map['isStreaming'] as bool? ?? false,
      recordingDurationSeconds: (map['recordingDuration'] as num?)?.toInt() ?? 0,
      streamBitrateKbps: (map['streamBitrate'] as num?)?.toInt() ?? 0,
      streamFps: (map['streamFps'] as num?)?.toInt() ?? 30,
      isOverlayVisible: map['isOverlayVisible'] as bool? ?? true,
      errorMessage: map['errorMessage'] as String?,
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? 85,
      streamingState: map['streamingState'] as String? ?? 'idle',
      serverUrl: map['serverUrl'] as String?,
      presetId: map['presetId'] as String?,
      streamWidth: (map['streamWidth'] as num?)?.toInt(),
      streamHeight: (map['streamHeight'] as num?)?.toInt(),
      isAudioMuted: map['isAudioMuted'] as bool?,
      isLocalProgramRecordingEnabled:
          map['isLocalProgramRecordingEnabled'] as bool?,
      hasStreamKey: map['hasStreamKey'] as bool? ?? false,
      maskedStreamKey: map['maskedStreamKey'] as String?,
      streamKey: map['streamKey'] as String?,
      zoom: (map['zoom'] as num?)?.toDouble(),
      minZoomLevel: (map['minZoomLevel'] as num?)?.toDouble(),
      maxZoomLevel: (map['maxZoomLevel'] as num?)?.toDouble(),
      hasUltraWide: map['hasUltraWide'] as bool?,
    );
  }
}
