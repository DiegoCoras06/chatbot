import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'speech_motion.dart';

class VoiceTools {
  VoiceTools._() {
    _tts.setStartHandler(motion.start);
    _tts.setProgressHandler(
      (text, start, end, _) => motion.progress(text, start, end),
    );
    _tts.setCompletionHandler(_finishAudio);
    _tts.setCancelHandler(_finishAudio);
    _tts.setErrorHandler((_) => _finishAudio());
  }
  static final shared = VoiceTools._();

  final _speech = SpeechToText();
  final _tts = FlutterTts();
  final motion = SpeechMotion();
  int _generation = 0;
  bool _ready = false;
  double _volume = .85;

  double get volume => _volume;

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _tts.setVolume(_volume);
  }

  void _finishAudio() {
    if (motion.active) motion.finish();
  }

  String? _locale;
  void Function(String)? _onStatus;
  void Function()? _onError;

  Future<bool> prepare({
    required void Function(String) onStatus,
    required void Function() onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    if (!_ready) {
      _ready = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
        onStatus: (status) => _onStatus?.call(status),
        onError: (_) => _onError?.call(),
      );
      if (_ready) {
        final locales = await _speech.locales();
        final spanish = locales.where(
          (value) => value.localeId.toLowerCase().startsWith('es'),
        );
        final peru = spanish.where(
          (value) =>
              value.localeId.toLowerCase().replaceAll('_', '-') == 'es-pe',
        );
        _locale =
            (peru.isNotEmpty ? peru.first : spanish.firstOrNull)?.localeId;
      }
    }
    return _ready;
  }

  Future<void> listen(void Function(String) onWords) async {
    await _speech.listen(
      onResult: (result) => onWords(result.recognizedWords),
      listenOptions: SpeechListenOptions(
        localeId: _locale ?? 'es-PE',
        listenFor: const Duration(seconds: 40),
        pauseFor: const Duration(seconds: 4),
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        partialResults: true,
      ),
    );
  }

  Future<void> stopListening() => _speech.stop();
  Future<void> cancelListening() async {
    _onStatus = null;
    _onError = null;
    if (_ready) await _speech.cancel();
  }

  Future<void> stopSpeaking() async {
    _generation++;
    motion.finish();
    await _tts.stop();
  }

  Future<void> speak(String text) async {
    final generation = ++_generation;
    await _tts.awaitSpeakCompletion(true);
    final peruvian = await _tts.isLanguageAvailable('es-PE');
    await _tts.setLanguage(
      peruvian == true || peruvian == 1 ? 'es-PE' : 'es-ES',
    );
    await _tts.setSpeechRate(0.46);
    await _tts.setVolume(_volume);
    if (generation != _generation) return;
    motion.prepare(text);
    try {
      if (await _tts.speak(text) == 0 && generation == _generation) {
        throw StateError('El dispositivo no pudo reproducir la voz.');
      }
    } finally {
      if (generation == _generation) motion.finish();
    }
  }
}
