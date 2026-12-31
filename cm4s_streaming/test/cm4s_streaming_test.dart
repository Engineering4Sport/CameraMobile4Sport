import 'package:cm4s_core/cm4s_core.dart';
import 'package:cm4s_streaming/cm4s_streaming.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cm4s_streaming Core Streaming & Config Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Cm4sStreamingOptions configures channel namespace and OAuth/pairing schemes', () {
      final prevNamespace = Cm4sStreamingOptions.channelNamespace;
      final prevOAuth = OAuthConfig.redirectScheme;
      final prevPairing = PairingSchemeHelper.defaultScheme;
      addTearDown(() {
        Cm4sStreamingOptions.configure(
          channelNamespace: prevNamespace,
          oauthRedirectScheme: prevOAuth,
          pairingScheme: prevPairing,
        );
      });

      Cm4sStreamingOptions.configure(
        channelNamespace: 'org.engineering4sport.cm4s',
        oauthRedirectScheme: 'org.engineering4sport.soccerlive',
        pairingScheme: 'soccerlive',
      );

      expect(
        Cm4sStreamingOptions.liveStreamBridgeChannel,
        equals('org.engineering4sport.cm4s/live_stream_bridge'),
      );
      expect(
        OAuthConfig.redirectUri,
        equals('org.engineering4sport.soccerlive:/oauth2redirect'),
      );
      expect(
        PairingSchemeHelper.buildUri(host: '192.168.1.10', code: 'SL-100'),
        equals('soccerlive://192.168.1.10:8080/SL-100'),
      );
    });

    test('StreamConfig implements StreamConfigPayloadSource and never writes streamKey to prefs', () async {
      const config = StreamConfig(
        serverUrl: 'rtmps://a.rtmps.youtube.com/live2',
        streamKey: 'raw-secret-never-persist',
        credentialReference: 'cred_ref_1',
        scoreboardStyleId: 'tvProBroadcast',
      );

      expect(config, isA<StreamConfigPayloadSource>());
      expect(config.toSafeMap().containsKey('streamKey'), isFalse);

      await config.saveToPreferences();
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains('raw-secret-never-persist')));
      }
    });

    test('VideoStorageService sanitizes paths without sport-specific assumptions', () {
      expect(
        VideoStorageService.sanitizeFolderName('  Movies/CameraMobile4Sport/mecze/  '),
        equals('Movies/CameraMobile4Sport/mecze'),
      );
      expect(
        VideoStorageService.isPublicMediaSubPath('Movies/CameraMobile4Sport/mecze'),
        isTrue,
      );
    });
  });
}
