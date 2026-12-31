import 'dart:convert';
import '../models/connection_state.dart';

/// Zwycięzca dwukierunkowego uzgadniania stanu po odtworzeniu połączenia P2P.
enum P2PAuthoritativeWinner { local, remote }

/// Trwały deskryptor aktywnej sesji P2P (czysty Dart — zero kluczy/sekretów).
/// Pozwala odtworzyć połączenie po restarcie dowolnego telefonu, dopóki
/// sesja nie zostanie jawnie zamknięta przez telefon sterujący (Phone B).
class P2PSessionDescriptor {
  final String sessionId;
  final String pairingCode;
  final DeviceRole role;
  final bool isHost;
  final String hostAddress;
  final String remotePeerAddress;
  final int serverPort;
  final String remoteDeviceName;
  final bool isSessionActive;
  final bool isBroadcastActive;
  final bool isStreaming;
  final bool isRecording;
  final bool terminatedByController;
  final int configRevision;
  final int updatedAtMs;
  final String matchSummary;

  const P2PSessionDescriptor({
    required this.sessionId,
    required this.pairingCode,
    required this.role,
    required this.isHost,
    required this.hostAddress,
    this.remotePeerAddress = '',
    this.serverPort = 8080,
    this.remoteDeviceName = '',
    this.isSessionActive = true,
    this.isBroadcastActive = false,
    this.isStreaming = false,
    this.isRecording = false,
    this.terminatedByController = false,
    this.configRevision = 0,
    this.updatedAtMs = 0,
    this.matchSummary = '',
  });

  bool get canAutoRecover =>
      isSessionActive &&
      !terminatedByController &&
      role != DeviceRole.singlePhoneAllInOne &&
      role != DeviceRole.none &&
      pairingCode.trim().isNotEmpty;

  P2PSessionDescriptor copyWith({
    String? sessionId,
    String? pairingCode,
    DeviceRole? role,
    bool? isHost,
    String? hostAddress,
    String? remotePeerAddress,
    int? serverPort,
    String? remoteDeviceName,
    bool? isSessionActive,
    bool? isBroadcastActive,
    bool? isStreaming,
    bool? isRecording,
    bool? terminatedByController,
    int? configRevision,
    int? updatedAtMs,
    String? matchSummary,
  }) {
    return P2PSessionDescriptor(
      sessionId: sessionId ?? this.sessionId,
      pairingCode: pairingCode ?? this.pairingCode,
      role: role ?? this.role,
      isHost: isHost ?? this.isHost,
      hostAddress: hostAddress ?? this.hostAddress,
      remotePeerAddress: remotePeerAddress ?? this.remotePeerAddress,
      serverPort: serverPort ?? this.serverPort,
      remoteDeviceName: remoteDeviceName ?? this.remoteDeviceName,
      isSessionActive: isSessionActive ?? this.isSessionActive,
      isBroadcastActive: isBroadcastActive ?? this.isBroadcastActive,
      isStreaming: isStreaming ?? this.isStreaming,
      isRecording: isRecording ?? this.isRecording,
      terminatedByController:
          terminatedByController ?? this.terminatedByController,
      configRevision: configRevision ?? this.configRevision,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      matchSummary: matchSummary ?? this.matchSummary,
    );
  }

  Map<String, dynamic> toMap() => {
    'sessionId': sessionId,
    'pairingCode': pairingCode,
    'role': role.name,
    'isHost': isHost,
    'hostAddress': hostAddress,
    'remotePeerAddress': remotePeerAddress,
    'serverPort': serverPort,
    'remoteDeviceName': remoteDeviceName,
    'isSessionActive': isSessionActive,
    'isBroadcastActive': isBroadcastActive,
    'isStreaming': isStreaming,
    'isRecording': isRecording,
    'terminatedByController': terminatedByController,
    'configRevision': configRevision,
    'updatedAtMs': updatedAtMs,
    'matchSummary': matchSummary,
  };

  factory P2PSessionDescriptor.fromMap(Map<String, dynamic> map) {
    final rawRole = map['role'] as String? ?? '';
    final parsedRole = DeviceRole.values.firstWhere(
      (r) => r.name == rawRole || r.idName == rawRole,
      orElse: () => DeviceRole.none,
    );
    return P2PSessionDescriptor(
      sessionId: map['sessionId'] as String? ?? '',
      pairingCode: map['pairingCode'] as String? ?? '',
      role: parsedRole,
      isHost: map['isHost'] as bool? ?? false,
      hostAddress: map['hostAddress'] as String? ?? '',
      remotePeerAddress: map['remotePeerAddress'] as String? ?? '',
      serverPort: (map['serverPort'] as num?)?.toInt() ?? 8080,
      remoteDeviceName: map['remoteDeviceName'] as String? ?? '',
      isSessionActive: map['isSessionActive'] as bool? ?? false,
      isBroadcastActive: map['isBroadcastActive'] as bool? ?? false,
      isStreaming: map['isStreaming'] as bool? ?? false,
      isRecording: map['isRecording'] as bool? ?? false,
      terminatedByController: map['terminatedByController'] as bool? ?? false,
      configRevision: (map['configRevision'] as num?)?.toInt() ?? 0,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
      matchSummary: map['matchSummary'] as String? ?? '',
    );
  }

  String toJson() => jsonEncode(toMap());

  static P2PSessionDescriptor? tryFromJson(String? source) {
    if (source == null || source.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map) {
        return P2PSessionDescriptor.fromMap(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }
}

/// Pakiet wykrywania aktywnych sesji w sieci lokalnej LAN (UDP broadcast).
/// SEC-1: NIGDY nie zawiera kluczy strumienia, tokenów OAuth ani sekretów.
class P2PDiscoveryPacket {
  static const String protocolTag = 'cm4s_p2p_v1';

  static const String kindProbe = 'probe';
  static const String kindAnnounce = 'announce';
  static const String kindHostReady = 'hostReady';
  static const String kindSessionClosed = 'sessionClosed';

  final String kind;
  final String senderId;
  final String sessionId;
  final String pairingCode;
  final String senderRole;
  final bool isHost;
  final String hostIp;
  final int port;
  final String deviceName;
  final bool isSessionActive;
  final bool isBroadcastActive;
  final bool isStreaming;
  final bool isRecording;
  final bool terminatedByController;
  final int configRevision;
  final int updatedAtMs;
  final String matchSummary;

  const P2PDiscoveryPacket({
    required this.kind,
    required this.senderId,
    this.sessionId = '',
    this.pairingCode = '',
    this.senderRole = 'unknown',
    this.isHost = false,
    this.hostIp = '',
    this.port = 8080,
    this.deviceName = '',
    this.isSessionActive = false,
    this.isBroadcastActive = false,
    this.isStreaming = false,
    this.isRecording = false,
    this.terminatedByController = false,
    this.configRevision = 0,
    this.updatedAtMs = 0,
    this.matchSummary = '',
  });

  P2PDiscoveryPacket copyWith({
    String? kind,
    String? hostIp,
    int? port,
    int? updatedAtMs,
  }) {
    return P2PDiscoveryPacket(
      kind: kind ?? this.kind,
      senderId: senderId,
      sessionId: sessionId,
      pairingCode: pairingCode,
      senderRole: senderRole,
      isHost: isHost,
      hostIp: hostIp ?? this.hostIp,
      port: port ?? this.port,
      deviceName: deviceName,
      isSessionActive: isSessionActive,
      isBroadcastActive: isBroadcastActive,
      isStreaming: isStreaming,
      isRecording: isRecording,
      terminatedByController: terminatedByController,
      configRevision: configRevision,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      matchSummary: matchSummary,
    );
  }

  Map<String, dynamic> toMap() => {
    'proto': protocolTag,
    'kind': kind,
    'senderId': senderId,
    'sessionId': sessionId,
    'pairingCode': pairingCode,
    'senderRole': senderRole,
    'isHost': isHost,
    'hostIp': hostIp,
    'port': port,
    'deviceName': deviceName,
    'isSessionActive': isSessionActive,
    'isBroadcastActive': isBroadcastActive,
    'isStreaming': isStreaming,
    'isRecording': isRecording,
    'terminatedByController': terminatedByController,
    'configRevision': configRevision,
    'updatedAtMs': updatedAtMs,
    'matchSummary': matchSummary,
  };

  String toJson() => jsonEncode(toMap());

  static P2PDiscoveryPacket? tryFromJson(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) return null;
      if (decoded['proto'] != protocolTag) return null;
      final kind = decoded['kind'] as String? ?? '';
      final senderId = decoded['senderId'] as String? ?? '';
      if (kind.isEmpty || senderId.isEmpty) return null;
      return P2PDiscoveryPacket(
        kind: kind,
        senderId: senderId,
        sessionId: decoded['sessionId'] as String? ?? '',
        pairingCode: decoded['pairingCode'] as String? ?? '',
        senderRole: decoded['senderRole'] as String? ?? 'unknown',
        isHost: decoded['isHost'] as bool? ?? false,
        hostIp: decoded['hostIp'] as String? ?? '',
        port: (decoded['port'] as num?)?.toInt() ?? 8080,
        deviceName: decoded['deviceName'] as String? ?? '',
        isSessionActive: decoded['isSessionActive'] as bool? ?? false,
        isBroadcastActive: decoded['isBroadcastActive'] as bool? ?? false,
        isStreaming: decoded['isStreaming'] as bool? ?? false,
        isRecording: decoded['isRecording'] as bool? ?? false,
        terminatedByController:
            decoded['terminatedByController'] as bool? ?? false,
        configRevision: (decoded['configRevision'] as num?)?.toInt() ?? 0,
        updatedAtMs: (decoded['updatedAtMs'] as num?)?.toInt() ?? 0,
        matchSummary: decoded['matchSummary'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Metadane porównawcze do deterministycznego rozstrzygania, który telefon
/// posiada aktualną, autorytatywną konfigurację po ponownym połączeniu P2P.
class P2PPeerStateMeta {
  final String senderRole;
  final bool isConfigFresh;
  final bool isStreaming;
  final bool isRecording;
  final bool hasMatchProgress;
  final int configRevision;
  final int stateUpdatedAtMs;

  const P2PPeerStateMeta({
    required this.senderRole,
    required this.isConfigFresh,
    this.isStreaming = false,
    this.isRecording = false,
    this.hasMatchProgress = false,
    this.configRevision = 0,
    this.stateUpdatedAtMs = 0,
  });

  bool get isBroadcastingOrRecording => isStreaming || isRecording;

  bool get isControllerRole =>
      senderRole == DeviceRole.scorerPhoneB.idName ||
      senderRole == DeviceRole.scorerPhoneB.name;
}

/// Deterministyczny arbitraż dwukierunkowej synchronizacji konfiguracji:
/// 1. Jeśli jeden z telefonów ma wyczyszczoną/domyślną konfigurację (`isConfigFresh`),
///    zawsze wygrywa drugi telefon z zachowaną konfiguracją.
/// 2. Jeśli jeden z telefonów aktualnie nadaje Live lub nagrywa MP4, jego aktywny
///    stan nigdy nie zostaje nadpisany przez zrestartowanego sąsiada.
/// 3. Jeśli jeden z telefonów posiada postęp meczu (punkty/sety/stoper/nazwy),
///    a drugi ma czysty stan początkowy, wygrywa telefon z postępem.
/// 4. W przeciwnym razie wygrywa wyższa `configRevision`, następnie nowszy `stateUpdatedAtMs`,
///    a przy pełnym remisie autorytetem jest kontroler (`phone_b_controller`).
P2PAuthoritativeWinner decideP2PAuthoritativeSource({
  required P2PPeerStateMeta local,
  required P2PPeerStateMeta remote,
}) {
  if (local.isConfigFresh && !remote.isConfigFresh) {
    return P2PAuthoritativeWinner.remote;
  }
  if (!local.isConfigFresh && remote.isConfigFresh) {
    return P2PAuthoritativeWinner.local;
  }

  if (remote.isBroadcastingOrRecording && !local.isBroadcastingOrRecording) {
    return P2PAuthoritativeWinner.remote;
  }
  if (local.isBroadcastingOrRecording && !remote.isBroadcastingOrRecording) {
    return P2PAuthoritativeWinner.local;
  }

  if (remote.hasMatchProgress && !local.hasMatchProgress) {
    return P2PAuthoritativeWinner.remote;
  }
  if (local.hasMatchProgress && !remote.hasMatchProgress) {
    return P2PAuthoritativeWinner.local;
  }

  if (remote.configRevision != local.configRevision) {
    return remote.configRevision > local.configRevision
        ? P2PAuthoritativeWinner.remote
        : P2PAuthoritativeWinner.local;
  }

  if (remote.stateUpdatedAtMs != local.stateUpdatedAtMs) {
    return remote.stateUpdatedAtMs > local.stateUpdatedAtMs
        ? P2PAuthoritativeWinner.remote
        : P2PAuthoritativeWinner.local;
  }

  if (remote.isControllerRole && !local.isControllerRole) {
    return P2PAuthoritativeWinner.remote;
  }
  return P2PAuthoritativeWinner.local;
}

/// Wyznacza komplementarną rolę urządzenia na podstawie roli aktywnego partnera w LAN.
DeviceRole inferComplementaryP2PRole(String remoteRoleId) {
  if (remoteRoleId == DeviceRole.cameraPhoneA.idName ||
      remoteRoleId == DeviceRole.cameraPhoneA.name) {
    return DeviceRole.scorerPhoneB;
  }
  return DeviceRole.cameraPhoneA;
}
