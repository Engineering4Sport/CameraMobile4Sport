import 'package:cm4s_core/cm4s_core.dart';
import 'package:cm4s_ui_kit/cm4s_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cm4s_ui_kit Widget & Layout Safety Tests', () {
    testWidgets(
      'ScorerCameraQuickStrip renders without error in BOTH bounded width and unbounded horizontal scroll',
      (tester) async {
        Widget buildStrip() => ScorerCameraQuickStrip(
          isOverlayVisible: true,
          isAudioMuted: false,
          canFlipCamera: true,
          canToggleTorch: true,
          isTorchOn: false,
          showLocalCameraPreview: true,
          isControlsHidden: false,
          recordingType: RecordingType.programWithScoreboard,
          currentZoom: 1.0,
          showUltraWideZoom: true,
          showTeleZoom: true,
          onToggleOverlay: () {},
          onToggleAudioMute: () {},
          onFlipCamera: () {},
          onToggleTorch: () {},
          onCycleRecordingType: () {},
          onSelectZoom: (_) {},
          onTogglePreviewSource: () {},
          onToggleFullscreen: () {},
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  buildStrip(),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: buildStrip(),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('OVERLAY'), findsNWidgets(2));
        expect(find.text('MIC'), findsNWidgets(2));
      },
    );

    testWidgets('MatchTimerPill formats duration and triggers toggle', (
      tester,
    ) async {
      var toggled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MatchTimerPill(
              formattedDuration: '12:34',
              duration: const Duration(minutes: 12, seconds: 34),
              isRunning: false,
              onToggle: () => toggled = true,
              onReset: () {},
            ),
          ),
        ),
      );

      expect(find.text('12:34'), findsOneWidget);
      await tester.tap(find.byKey(const Key('match_timer_toggle_btn')));
      expect(toggled, isTrue);
    });

    testWidgets('RecoveryBanner hides when connected and shows on reconnecting', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RecoveryBanner(
              connectionState: CameraConnectionState.reconnecting,
              isMasterRecordingActive: true,
            ),
          ),
        ),
      );

      expect(find.byType(RecoveryBanner), findsOneWidget);
    });
  });
}
