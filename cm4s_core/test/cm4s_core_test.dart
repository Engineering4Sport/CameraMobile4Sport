import 'package:cm4s_core/cm4s_core.dart';
import 'package:test/test.dart';

void main() {
  group('cm4s_core Pure Dart Contracts & Models', () {
    test('OAuthConfig supports configurable redirect scheme per sport app', () {
      final originalScheme = OAuthConfig.redirectScheme;
      addTearDown(() => OAuthConfig.configure(redirectScheme: originalScheme));

      OAuthConfig.configure(redirectScheme: 'org.engineering4sport.soccerlive');
      expect(
        OAuthConfig.redirectUri,
        equals('org.engineering4sport.soccerlive:/oauth2redirect'),
      );
      expect(OAuthConfig.isValidClientId('GOCSPX-secret-123456'), isFalse);
      expect(
        OAuthConfig.isValidClientId('1234567890-abc.apps.googleusercontent.com'),
        isTrue,
      );
    });

    test('PairingSchemeHelper parses both cm4s and app-specific schemes', () {
      final parsedCm4s = PairingSchemeHelper.parse(
        'cm4s://192.168.1.50:8080/CM-1001',
      );
      expect(parsedCm4s, isNotNull);
      expect(parsedCm4s!.host, equals('192.168.1.50'));
      expect(parsedCm4s.code, equals('CM-1001'));

      final parsedVolley = PairingSchemeHelper.parse(
        'volleylive://192.168.1.51:8080/VL-2002',
      );
      expect(parsedVolley, isNotNull);
      expect(parsedVolley!.code, equals('VL-2002'));
    });

    test('InMemoryOfflineEventQueue preserves FIFO order and stops on failure', () async {
      final queue = InMemoryOfflineEventQueue<int>(maxCapacity: 3);
      await queue.enqueue(1);
      await queue.enqueue(2);
      await queue.enqueue(3);
      await queue.enqueue(4); // evicts 1

      final sent = <int>[];
      final count = await queue.flush((item) async {
        if (item == 3) return false;
        sent.add(item);
        return true;
      });
      expect(count, equals(1));
      expect(sent, equals([2]));
      expect(queue.pendingCount, equals(2));
    });

    test('CameraSettings serializes NormalizedPoint without dart:ui', () {
      const settings = CameraSettings(
        focusPoint: NormalizedPoint(0.25, 0.75),
        exposurePoint: NormalizedPoint(0.5, 0.5),
      );
      final restored = CameraSettings.fromMap(settings.toJson());
      expect(restored.focusPoint, equals(const NormalizedPoint(0.25, 0.75)));
      expect(restored.exposurePoint, equals(const NormalizedPoint(0.5, 0.5)));
    });

    test('PhoneAStatusSyncPayload never leaks streamKey into P2P map', () {
      const sync = PhoneAStatusSyncPayload(
        isRecording: false,
        isStreaming: true,
        hasStreamKey: true,
        streamKey: 'raw-secret-key',
      );
      expect(sync.toMap().containsKey('streamKey'), isFalse);
    });
  });
}
