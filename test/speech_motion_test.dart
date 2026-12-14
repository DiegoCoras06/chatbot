import 'package:agora_socratica/speech_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la mandíbula sigue el inicio y el progreso del TTS', () {
    var now = Duration.zero;
    final motion = SpeechMotion(clock: () => now);
    addTearDown(motion.dispose);

    motion.prepare('ma o');
    expect(motion.sample().open, 0);
    motion.start();
    expect(motion.active, isTrue);
    expect(motion.sample().open, lessThan(.1));
    now += const Duration(milliseconds: 95);
    expect(motion.sample().open, greaterThan(.8));

    motion.progress('ma o', 3, 4);
    expect(motion.sample().width, lessThan(.8));
    motion.finish();
    expect(motion.active, isFalse);
    expect(motion.sample().open, 0);

    motion.progress('ma o', 3, 4);
    expect(motion.sample().open, 0);
  });

  test('ignora notificaciones de otro texto o fuera de orden', () {
    final motion = SpeechMotion(clock: () => Duration.zero);
    addTearDown(motion.dispose);
    motion.prepare('ma o');
    motion.start();
    motion.progress('ma o', 3, 4);
    final rounded = motion.sample().width;
    motion.progress('otra lectura', 2, 4);
    motion.progress('ma o', 1, 2);
    expect(motion.sample().width, rounded);
  });
}
