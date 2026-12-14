import 'dart:math' as math;
import 'package:flutter/foundation.dart';

class MouthPose {
  const MouthPose(this.open, this.width);
  const MouthPose.closed() : this(0, 1);

  final double open;
  final double width;

  static MouthPose at(String text, double cursor) {
    if (cursor < 0 || cursor >= text.length) return const MouthPose.closed();
    final index = cursor.floor();
    final fraction = cursor - index;
    final pose = _phoneme(text, index);
    final next = index + 1 < text.length
        ? _phoneme(text, index + 1)
        : const MouthPose.closed();
    final transition = ((fraction - .72) / .28).clamp(0.0, 1.0);
    final mix = transition * transition * (3 - 2 * transition);
    final emphasis = .65 + .35 * math.sin(fraction * math.pi);
    return MouthPose(
      pose.open * emphasis * (1 - mix) + next.open * .65 * mix,
      pose.width * (1 - mix) + next.width * mix,
    );
  }

  static MouthPose _phoneme(String text, int index) {
    final letter = text[index].toLowerCase();
    final previous = index > 0 ? text[index - 1].toLowerCase() : '';
    final next = index + 1 < text.length ? text[index + 1].toLowerCase() : '';
    if (letter == 'u' &&
        (previous == 'q' || previous == 'g') &&
        ('eiéí'.contains(next) && next.isNotEmpty)) {
      return const MouthPose(.20, 1.02);
    }
    final (opening, width) = switch (letter) {
      'a' || 'á' => (.96, .98),
      'e' || 'é' => (.64, 1.26),
      'i' || 'í' => (.39, 1.34),
      'o' || 'ó' => (.78, .72),
      'u' || 'ú' || 'ü' => (.56, .61),
      'm' || 'b' || 'p' => (.035, .93),
      'f' || 'v' => (.18, 1.16),
      's' || 'z' => (.23, 1.18),
      'h' when previous == 'c' => (.26, .86),
      ' ' ||
      ',' ||
      '.' ||
      '!' ||
      '?' ||
      ';' ||
      ':' ||
      '¿' ||
      '¡' ||
      '\n' ||
      '\r' => (0.0, 1.0),
      _ => (.30, 1.08),
    };
    return MouthPose(opening, width);
  }
}

/// Flutter TTS supplies text offsets, not a viseme or microphone stream.
class SpeechMotion extends ChangeNotifier {
  SpeechMotion({Duration Function()? clock})
    : _clock = clock ?? _monotonicClock();

  static Duration Function() _monotonicClock() {
    final timer = Stopwatch()..start();
    return () => timer.elapsed;
  }

  final Duration Function() _clock;
  String _text = '';
  bool _active = false;
  Duration _anchor = Duration.zero;
  int _offset = 0;
  int? _end;
  double _millisecondsPerLetter = 66;

  bool get active => _active;
  String get caption {
    if (!_active) return '';
    if (_end == null) return _text;
    final first = _text.lastIndexOf(' ', math.max(0, _offset - 28));
    final last = _text.indexOf(' ', math.min(_offset + 38, _text.length));
    return _text.substring(
      first < 0 ? 0 : first + 1,
      last < 0 ? _text.length : last,
    );
  }

  void prepare(String text) {
    finish();
    _text = text;
  }

  void start() {
    if (_active || _text.isEmpty) return;
    _active = true;
    _anchor = _clock();
    notifyListeners();
  }

  void progress(String text, int startIndex, int endIndex) {
    if (!_active ||
        text != _text ||
        startIndex < _offset ||
        startIndex < 0 ||
        startIndex >= _text.length) {
      return;
    }
    if (_end != null && startIndex > _offset) {
      final observed =
          (_clock() - _anchor).inMilliseconds / (startIndex - _offset);
      if (observed >= 25 && observed <= 145) {
        _millisecondsPerLetter = _millisecondsPerLetter * .64 + observed * .36;
      }
    }
    _offset = startIndex;
    _end = endIndex.clamp(startIndex + 1, _text.length);
    _anchor = _clock();
    notifyListeners();
  }

  MouthPose sample() {
    if (!_active) return const MouthPose.closed();
    final elapsed = (_clock() - _anchor).inMilliseconds;
    final cursor = _offset + math.max(0, elapsed) / _millisecondsPerLetter;
    if (_end case final end? when cursor >= end + 1) {
      return const MouthPose.closed();
    }
    return MouthPose.at(_text, cursor);
  }

  void finish() {
    final wasActive = _active;
    _active = false;
    _text = '';
    _offset = 0;
    _end = null;
    _millisecondsPerLetter = 66;
    if (wasActive) notifyListeners();
  }
}
