import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:agora_socratica/account_views.dart';
import 'package:agora_socratica/portrait_stage.dart';
import 'package:agora_socratica/speech_motion.dart';
import 'package:agora_socratica/tutor.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('lee intervenciones sin pregunta y conserva respuestas previas', () {
    final modern = TutorReply.fromJson({
      'origin': 'ia',
      'category': 'explicación',
      'question': '',
      'feedback': '',
      'body': 'Una **premisa** apoya una conclusión.',
    });
    expect(modern.question, isEmpty);
    expect(modern.content, contains('**premisa**'));
    expect(modern.spoken, 'Una premisa apoya una conclusión.');
    final previous = TutorReply.fromJson({
      'origin': 'ia',
      'category': 'pregunta',
      'question': '¿Cuál es tu evidencia?',
      'feedback': '',
    });
    expect(previous.spoken, '¿Cuál es tu evidencia?');
  });

  testWidgets('el acceso muestra el retrato y permite abrir el registro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = TutorClient();
    addTearDown(client.close);
    await tester.pumpWidget(MaterialApp(home: AccountPage(client: client)));
    expect(find.byType(PortraitStage), findsOneWidget);
    final signup = find.text('Crear una cuenta');
    await tester.ensureVisible(signup);
    await tester.tap(signup);
    await tester.pump();
    expect(find.text('Nombre'), findsOneWidget);
  });

  testWidgets(
    'la imagen visible articula los labios y los cierra al detenerse',
    (tester) async {
      final index = GlobalKey();
      final speech = SpeechMotion(clock: () => Duration.zero);
      addTearDown(speech.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: index,
                  child: SizedBox(
                    width: 400,
                    height: 360,
                    child: PortraitStage(speech: speech),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<Uint8List> pixels() async {
        return (await tester.runAsync(() async {
          final render =
              index.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final frame = await render.toImage();
          try {
            return (await frame.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
          } finally {
            frame.dispose();
          }
        }))!;
      }

      int countSkin(Uint8List frame) {
        var count = 0;
        for (var y = 133; y < 215; y++) {
          for (var x = 145; x < 255; x++) {
            final i = (y * 400 + x) * 4;
            if (frame[i] > frame[i + 2] + 5) count++;
          }
        }
        return count;
      }

      var resting = await pixels();
      for (var n = 0; n < 25 && countSkin(resting) < 250; n++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
        resting = await pixels();
      }
      expect(countSkin(resting), greaterThan(250));
      speech.prepare('a');
      speech.start();
      await tester.pump(const Duration(milliseconds: 16));
      final speaking = await pixels();
      expect(speaking, isNot(resting));
      var mouthPixels = 0;
      for (var y = 221; y < 261; y++) {
        for (var x = 167; x < 235; x++) {
          final i = (y * 400 + x) * 4;
          if ((speaking[i] - resting[i]).abs() >= 12) mouthPixels++;
        }
      }
      expect(mouthPixels, greaterThan(40));
      speech.finish();
      await tester.pump();
      expect(await pixels(), orderedEquals(resting));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
