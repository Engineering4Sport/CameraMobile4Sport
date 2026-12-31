import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:cm4s_core/cm4s_core.dart';
import 'local_signaling_service.dart';

/// Kontrakt serwisu wykrywania aktywnych sesji P2P w lokalnej sieci Wi-Fi (UDP LAN).
abstract class IPeerDiscoveryService {
  String get senderId;
  Stream<P2PDiscoveryPacket> get packets;
  List<P2PDiscoveryPacket> get activePeers;

  Future<void> start({P2PDiscoveryPacket? Function()? beaconBuilder});
  void updateBeaconBuilder(P2PDiscoveryPacket? Function()? beaconBuilder);
  void registerKnownPeerIp(String ip);
  Future<void> sendProbe();
  Future<void> broadcastNow([P2PDiscoveryPacket? overridePacket]);
  Future<void> stop();
  void dispose();
}

class _DiscoveredPeerEntry {
  final P2PDiscoveryPacket packet;
  final DateTime seenAt;

  const _DiscoveredPeerEntry(this.packet, this.seenAt);
}

/// Dwukierunkowy mechanizm wykrywania aktywnych sesji P2P w sieci LAN (UDP).
///
/// Zaprojektowany na realne sieci hal sportowych, mesh `/22` (np. TP-Link Deco)
/// oraz Android 14–16 z aktywnym VPN, gdzie globalny broadcast `255.255.255.255`
/// bywa blokowany (`EPERM` / `errno = 1`):
/// 1. Wysyła pakiety bezpośrednio (unicast) do znanych adresów IP partnerów.
/// 2. Obsługuje multicast LAN (`239.255.45.88`) oraz broadcast skierowany `/24` i `/22`.
/// 3. Przy `probe` / `hostReady` / `sessionClosed` wykonuje błyskawiczny unicastowy
///    sweep bieżącej podsieci `/24` (omija blokady broadcastu na AP/VPN).
class LocalPeerDiscoveryService implements IPeerDiscoveryService {
  static const int kDefaultDiscoveryPort = 45880;
  static const String kMulticastGroupAddress = '239.255.45.88';
  static const Duration kDefaultBeaconInterval = Duration(milliseconds: 2500);
  static const Duration kDefaultPeerTtl = Duration(seconds: 12);

  final int discoveryPort;
  final Duration beaconInterval;
  final Duration peerTtl;
  final bool allowInTests;
  final String _senderId;

  final _packetController = StreamController<P2PDiscoveryPacket>.broadcast();
  final Map<String, _DiscoveredPeerEntry> _peersBySender = {};
  final Set<String> _knownPeerIps = {};

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _socketSub;
  Timer? _beaconTimer;
  Timer? _pruneTimer;
  P2PDiscoveryPacket? Function()? _beaconBuilder;
  bool _isRunning = false;
  bool _isDisposed = false;
  bool _globalBroadcastBlocked = false;
  bool _isUnicastSweepRunning = false;
  Future<void>? _startInFlight;

  LocalPeerDiscoveryService({
    this.discoveryPort = kDefaultDiscoveryPort,
    this.beaconInterval = kDefaultBeaconInterval,
    this.peerTtl = kDefaultPeerTtl,
    this.allowInTests = false,
    String? senderId,
  }) : _senderId =
           senderId ??
           'cm4s_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}';

  @override
  String get senderId => _senderId;

  @override
  Stream<P2PDiscoveryPacket> get packets => _packetController.stream;

  @override
  List<P2PDiscoveryPacket> get activePeers {
    _pruneExpiredPeers();
    final list = _peersBySender.values
        .map((e) => e.packet)
        .where((p) => p.isSessionActive && !p.terminatedByController)
        .toList();
    list.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return list;
  }

  @override
  void updateBeaconBuilder(P2PDiscoveryPacket? Function()? beaconBuilder) {
    _beaconBuilder = beaconBuilder;
  }

  @override
  void registerKnownPeerIp(String ip) {
    final clean = ip.trim();
    if (clean.isEmpty || clean == '127.0.0.1' || clean == '0.0.0.0') return;
    if (InternetAddress.tryParse(clean) != null) {
      _knownPeerIps.add(clean);
    }
  }

  @override
  Future<void> start({P2PDiscoveryPacket? Function()? beaconBuilder}) async {
    if (_isDisposed) return;
    if (beaconBuilder != null) {
      _beaconBuilder = beaconBuilder;
    }
    if (!allowInTests &&
        (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST'))) {
      return;
    }
    if (_isRunning && _socket != null) {
      return;
    }
    final inFlight = _startInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final future = _startInternal();
    _startInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_startInFlight, future)) {
        _startInFlight = null;
      }
    }
  }

  Future<void> _startInternal() async {
    if (_isDisposed || (_isRunning && _socket != null)) return;

    RawDatagramSocket? boundSocket;
    try {
      boundSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
    } catch (e) {
      debugPrint(
        '[LocalPeerDiscovery] Port $discoveryPort busy ($e), falling back to ephemeral UDP port',
      );
      try {
        boundSocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      } catch (fallbackErr) {
        debugPrint('[LocalPeerDiscovery] UDP bind unavailable: $fallbackErr');
        return;
      }
    }

    if (_isDisposed) {
      try {
        boundSocket.close();
      } catch (_) {}
      return;
    }

    _socket = boundSocket;
    try {
      boundSocket.broadcastEnabled = true;
    } catch (_) {}
    await _joinMulticastBestEffort(boundSocket);

    if (_isDisposed || !identical(_socket, boundSocket)) return;

    _isRunning = true;
    _socketSub?.cancel();
    _socketSub = boundSocket.listen(
      _onSocketEvent,
      onError: (Object err) {
        final msg = err.toString();
        if (msg.contains('errno = 1') || msg.contains('Operation not permitted')) {
          _globalBroadcastBlocked = true;
          return;
        }
        debugPrint('[LocalPeerDiscovery] UDP socket error: $err');
      },
      cancelOnError: false,
    );

    _beaconTimer?.cancel();
    _beaconTimer = Timer.periodic(beaconInterval, (_) {
      final packet = _beaconBuilder?.call();
      if (packet != null &&
          packet.isSessionActive &&
          !packet.terminatedByController) {
        unawaited(broadcastNow(packet));
      }
    });

    _pruneTimer?.cancel();
    _pruneTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _pruneExpiredPeers();
    });
  }

  Future<void> _joinMulticastBestEffort(RawDatagramSocket? socket) async {
    if (socket == null) return;
    final group = InternetAddress(kMulticastGroupAddress);
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      var joined = false;
      for (final iface in interfaces) {
        final name = iface.name.toLowerCase();
        if (name.contains('wlan') ||
            name.contains('wifi') ||
            name.contains('ap') ||
            name.contains('swlan')) {
          try {
            socket.joinMulticast(group, iface);
            joined = true;
          } catch (_) {}
        }
      }
      if (!joined) {
        socket.joinMulticast(group);
      }
    } catch (_) {
      try {
        socket.joinMulticast(group);
      } catch (_) {}
    }
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _socket;
    if (socket == null) return;

    while (true) {
      final datagram = socket.receive();
      if (datagram == null) break;
      try {
        final raw = utf8.decode(datagram.data, allowMalformed: true);
        final parsed = P2PDiscoveryPacket.tryFromJson(raw);
        if (parsed == null) continue;
        if (parsed.senderId == _senderId) continue;

        final remoteIp = datagram.address.address;
        registerKnownPeerIp(remoteIp);

        final enriched = (parsed.hostIp.isEmpty ||
                parsed.hostIp == '127.0.0.1' ||
                parsed.hostIp == '0.0.0.0')
            ? parsed.copyWith(hostIp: remoteIp)
            : parsed;
        registerKnownPeerIp(enriched.hostIp);

        if (enriched.kind == P2PDiscoveryPacket.kindProbe) {
          final reply = _beaconBuilder?.call();
          if (reply != null &&
              reply.isSessionActive &&
              !reply.terminatedByController) {
            unawaited(
              _sendPacketBytes(
                utf8.encode(reply.toJson()),
                directTarget: datagram.address,
                directPort: datagram.port,
                includeBroadcasts: false,
              ),
            );
          }
          continue;
        }

        if (enriched.kind == P2PDiscoveryPacket.kindSessionClosed ||
            enriched.terminatedByController ||
            !enriched.isSessionActive) {
          _peersBySender.remove(enriched.senderId);
          if (enriched.sessionId.isNotEmpty) {
            _peersBySender.removeWhere(
              (_, entry) => entry.packet.sessionId == enriched.sessionId,
            );
          }
        } else {
          _peersBySender[enriched.senderId] = _DiscoveredPeerEntry(
            enriched,
            DateTime.now(),
          );
        }

        if (!_packetController.isClosed) {
          _packetController.add(enriched);
        }
      } catch (e) {
        debugPrint('[LocalPeerDiscovery] Datagram parse warning: $e');
      }
    }
  }

  @override
  Future<void> sendProbe() async {
    if (_isDisposed) return;
    if (!_isRunning) {
      await start();
    }
    final probe = P2PDiscoveryPacket(
      kind: P2PDiscoveryPacket.kindProbe,
      senderId: _senderId,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await broadcastNow(probe);
  }

  @override
  Future<void> broadcastNow([P2PDiscoveryPacket? overridePacket]) async {
    if (_isDisposed) return;
    final packet = overridePacket ?? _beaconBuilder?.call();
    if (packet == null) return;
    if (!_isRunning) {
      await start();
    }
    if (_socket == null) return;
    final bytes = utf8.encode(packet.toJson());
    await _sendPacketBytes(bytes, includeBroadcasts: true);

    final shouldSweepUnicast =
        packet.kind == P2PDiscoveryPacket.kindProbe ||
        packet.kind == P2PDiscoveryPacket.kindHostReady ||
        packet.kind == P2PDiscoveryPacket.kindSessionClosed;
    if (shouldSweepUnicast) {
      unawaited(_unicastSubnetSweep(bytes));
    }
  }

  Future<void> _sendPacketBytes(
    List<int> bytes, {
    InternetAddress? directTarget,
    int? directPort,
    bool includeBroadcasts = true,
  }) async {
    final socket = _socket;
    if (socket == null) return;

    final targets = <({InternetAddress addr, int port})>[];
    final seenTargets = <String>{};
    void addTarget(InternetAddress addr, int port) {
      final key = '${addr.address}:$port';
      if (seenTargets.add(key)) {
        targets.add((addr: addr, port: port));
      }
    }

    if (directTarget != null && directPort != null && directPort > 0) {
      addTarget(directTarget, directPort);
      if (directPort != discoveryPort) {
        addTarget(directTarget, discoveryPort);
      }
    }

    // 1. Bezpośredni unicast do wszystkich znanych adresów IP partnerów (działa mimo blokad broadcast/VPN)
    for (final peerIp in List.of(_knownPeerIps)) {
      final parsed = InternetAddress.tryParse(peerIp);
      if (parsed != null) {
        addTarget(parsed, discoveryPort);
      }
    }

    if (includeBroadcasts) {
      // 2. Multicast LAN (239.255.45.88)
      addTarget(InternetAddress(kMulticastGroupAddress), discoveryPort);

      // 3. Broadcast skierowany dla podsieci /24 oraz /22 (np. Deco 192.168.68.0/22 -> 192.168.71.255)
      final localIp = await LocalSignalingService.findLocalIpAddress();
      if (localIp != null) {
        final parts = localIp.split('.');
        if (parts.length == 4) {
          final third = int.tryParse(parts[2]);
          final b24 = InternetAddress.tryParse(
            '${parts[0]}.${parts[1]}.${parts[2]}.255',
          );
          if (b24 != null) addTarget(b24, discoveryPort);

          if (third != null) {
            final slash22Third = third | 3;
            if (slash22Third != third && slash22Third <= 255) {
              final b22 = InternetAddress.tryParse(
                '${parts[0]}.${parts[1]}.$slash22Third.255',
              );
              if (b22 != null) addTarget(b22, discoveryPort);
            }
          }
        }
      }

      // 4. Global broadcast 255.255.255.255 (pomijany, jeśli system/VPN zwrócił EPERM)
      if (!_globalBroadcastBlocked) {
        addTarget(InternetAddress('255.255.255.255'), discoveryPort);
      }
    }

    for (final target in targets) {
      try {
        socket.send(bytes, target.addr, target.port);
      } catch (e) {
        if (target.addr.address == '255.255.255.255') {
          _globalBroadcastBlocked = true;
        }
      }
    }
  }

  /// Wysyła szybki unicastowy pakiet po bieżącej podsieci `/24` (omija blokady broadcastu
  /// na routerach Wi-Fi i tunelach VPN, działa po wyczyszczeniu konfiguracji na jednym z telefonów).
  Future<void> _unicastSubnetSweep(List<int> bytes) async {
    if (_isDisposed || _isUnicastSweepRunning || _socket == null) return;
    final localIp = await LocalSignalingService.findLocalIpAddress();
    if (localIp == null) return;
    final parts = localIp.split('.');
    if (parts.length != 4) return;
    final selfLastOctet = int.tryParse(parts[3]);
    final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';

    _isUnicastSweepRunning = true;
    try {
      final socket = _socket;
      if (socket == null) return;
      for (var host = 1; host <= 254; host++) {
        if (_isDisposed || _socket == null) break;
        if (host == selfLastOctet) continue;
        final addr = InternetAddress.tryParse('$prefix.$host');
        if (addr != null) {
          try {
            socket.send(bytes, addr, discoveryPort);
          } catch (_) {}
        }
        if (host % 32 == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 4));
        }
      }
    } finally {
      _isUnicastSweepRunning = false;
    }
  }

  void _pruneExpiredPeers() {
    final now = DateTime.now();
    _peersBySender.removeWhere(
      (_, entry) => now.difference(entry.seenAt) > peerTtl,
    );
  }

  @override
  Future<void> stop() async {
    _isRunning = false;
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(stop());
    _peersBySender.clear();
    _knownPeerIps.clear();
    if (!_packetController.isClosed) {
      _packetController.close();
    }
  }
}
