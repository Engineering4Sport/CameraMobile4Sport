import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cm4s_streaming Security & Zero-Secrets Guard', () {
    final secretPatterns = <String, RegExp>{
      'Google OAuth Client Secret (GOCSPX)': RegExp(
        r'GOCSPX-[A-Za-z0-9\-_]{10,}',
      ),
      'Google API Key (AIza)': RegExp(r'AIza[0-9A-Za-z\-_]{20,}'),
      'Google OAuth Access Token (ya29)': RegExp(
        r'ya29\.[A-Za-z0-9\-._~+/]{12,}',
      ),
      'Hardcoded YouTube Stream Key': RegExp(
        r'\b[a-z0-9]{4}(?:-[a-z0-9]{4}){4}\b',
        caseSensitive: false,
      ),
      'Populated client_secret field': RegExp(
        r'"client_secret"\s*:\s*"[^"\s]{6,}"',
        caseSensitive: false,
      ),
    };

    test('No cm4s_streaming source files contain hardcoded secrets', () {
      final scanDirs = [Directory('lib'), Directory('android/src')];
      final findings = <String>[];

      for (final dir in scanDirs) {
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is! File) continue;
          final normalizedPath = entity.path.replaceAll('\\', '/');
          if (!normalizedPath.endsWith('.dart') &&
              !normalizedPath.endsWith('.kt') &&
              !normalizedPath.endsWith('.xml') &&
              !normalizedPath.endsWith('.json')) {
            continue;
          }

          final content = entity.readAsStringSync();
          for (final entry in secretPatterns.entries) {
            for (final match in entry.value.allMatches(content)) {
              final matchedText = match.group(0) ?? '';
              if (matchedText.toLowerCase() == 'xxxx-xxxx-xxxx-xxxx-xxxx') {
                continue;
              }
              findings.add('${entry.key} in $normalizedPath');
              break;
            }
          }
        }
      }

      expect(
        findings,
        isEmpty,
        reason: 'Detected potential hardcoded secret in cm4s_streaming: $findings',
      );
    });

    test(
      'SEC-3: RootEncoderLiveStreamService.kt never downgrades RTMPS to RTMP and enforces IPv4 + TLS :443',
      () {
        final ktFile = File(
          'android/src/main/kotlin/org/engineering4sport/cm4s/streaming/RootEncoderLiveStreamService.kt',
        );
        expect(ktFile.existsSync(), isTrue);
        final ktSource = ktFile.readAsStringSync();
        expect(ktSource, isNot(contains('a.rtmp.youtube.com')));
        expect(ktSource, isNot(contains('b.rtmp.youtube.com')));
        expect(ktSource, isNot(contains('replaceFirst("rtmps://", "rtmp://"')));
        expect(ktSource, contains('java.net.preferIPv4Stack'));
        expect(ktSource, contains('rtmps://\$host:\$port\$suffix'));
      },
    );

    test(
      'RootEncoderLiveStreamService sanitizes RTMP URL logs and enables compatible AAC audio for YouTube Live',
      () {
        final serviceFile = File(
          'android/src/main/kotlin/org/engineering4sport/cm4s/streaming/RootEncoderLiveStreamService.kt',
        );
        expect(serviceFile.existsSync(), isTrue);
        final content = serviceFile.readAsStringSync();
        expect(content, isNot(contains(r'RTMP connection started: $url')));
        expect(
          content,
          contains(r'RTMP connection started: ${sanitizeForLogs(url)}'),
        );
        expect(
          content,
          isNot(
            contains(
              'forceCodecType(CodecUtil.CodecType.HARDWARE, CodecUtil.CodecType.HARDWARE)',
            ),
          ),
        );
        expect(
          content,
          contains(
            'forceCodecType(CodecUtil.CodecType.HARDWARE, CodecUtil.CodecType.FIRST_COMPATIBLE_FOUND)',
          ),
        );
      },
    );

    test(
      'RootEncoderLiveStreamService guards coroutines and never calls bare getDeclaredField("cameraHandler")',
      () {
        final ktSource = File(
          'android/src/main/kotlin/org/engineering4sport/cm4s/streaming/RootEncoderLiveStreamService.kt',
        ).readAsStringSync();

        expect(ktSource, contains('CoroutineExceptionHandler'));
        expect(ktSource, isNot(contains('getDeclaredField("cameraHandler")')));
        expect(ktSource, contains('findFieldByNameOrType'));
        expect(ktSource, contains('applyPublicCameraSettings'));
        expect(ktSource, contains('camera.requestKeyFrame()'));
      },
    );
  });
}
