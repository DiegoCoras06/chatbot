import 'package:agora_socratica/avatar.dart';
import 'package:agora_socratica/speech_motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('prioriza los eventos activos sobre la intención pedagógica', () {
    expect(
      AvatarMode.resolve(speaking: true, thinking: true, hasTurn: true),
      AvatarMode.speaking,
    );
    expect(
      AvatarMode.resolve(listening: true, feedback: true),
      AvatarMode.listening,
    );
    expect(
      AvatarMode.resolve(error: true, interrupted: true),
      AvatarMode.error,
    );
    expect(AvatarMode.resolve(interrupted: true), AvatarMode.interrupted);
    expect(AvatarMode.resolve(feedback: true), AvatarMode.encouraging);
    expect(AvatarMode.resolve(hasTurn: true), AvatarMode.questioning);
  });

  test('quita el subtítulo y cierra la boca al interrumpir el TTS', () {
    final motion = SpeechMotion();
    addTearDown(motion.dispose);
    const words = 'Analiza los hechos y luego revisa tu hipótesis.';
    motion.prepare(words);
    expect(motion.caption, isEmpty);
    motion.start();
    expect(motion.caption, words);
    motion.progress(words, 0, 7);
    expect(motion.sample().open, greaterThan(0));
    motion.finish();
    expect(motion.caption, isEmpty);
    expect(motion.sample().open, 0);
  });

  testWidgets('el escenario carga el GLB y lo dibuja con movimiento reducido', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 360,
                child: SocratesStage(useModel: true),
              ),
            ),
          ),
        ),
      ),
    );
    final avatar = find.bySemanticsLabel('Mentora humanoide tridimensional');
    for (
      var attempt = 0;
      attempt < 30 && avatar.evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(avatar, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
