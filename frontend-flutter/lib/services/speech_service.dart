import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SpeechService extends ChangeNotifier {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _sttAvailable = false;
  bool _isListening = false;
  String _transcript = '';

  bool get isListening => _isListening;
  String get transcript => _transcript;

  SpeechService() {
    _initTts();
  }

  // ─── TTS Init ─────────────────────────────────────────────
  Future<void> _initTts() async {
    await _tts.setLanguage('nl-NL');
    await _tts.setSpeechRate(0.9);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
  }

  // ─── STT ──────────────────────────────────────────────────
  Future<bool> initStt() async {
    _sttAvailable = await _stt.initialize(
      onError: (e) => debugPrint('STT fout: $e'),
    );
    notifyListeners();
    return _sttAvailable;
  }

  /// Starts listening. Calls [onResult] with the final transcript.
  Future<void> startListening({required Function(String) onResult}) async {
    if (!_sttAvailable) await initStt();
    if (!_sttAvailable || _isListening) return;

    _transcript = '';
    _isListening = true;
    notifyListeners();

    await _stt.listen(
      onResult: (result) {
        _transcript = result.recognizedWords;
        notifyListeners();
        if (result.finalResult) {
          _isListening = false;
          notifyListeners();
          onResult(_transcript);
        }
      },
      localeId: 'nl_NL',
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 4),
      cancelOnError: true,
    );
  }

  Future<void> stopListening() async {
    await _stt.stop();
    _isListening = false;
    notifyListeners();
  }

  /// Toggles listening state (for steering wheel play/pause).
  Future<void> toggle({required Function(String) onResult}) async {
    if (_isListening) {
      await stopListening();
    } else {
      await startListening(onResult: onResult);
    }
  }

  // ─── TTS ──────────────────────────────────────────────────
  Future<void> speak(String text) async {
    await _tts.stop();
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() async {
    await _tts.stop();
  }

  @override
  void dispose() {
    _stt.stop();
    _tts.stop();
    super.dispose();
  }
}
