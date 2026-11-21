import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Read-aloud support, for farmers who cannot read the screen.
///
/// This is a best-effort feature by nature: whether Hindi, Marathi or Telugu
/// speech is actually available depends on what the phone's TTS engine has
/// downloaded. The service reports that honestly via [lastLanguageAvailable]
/// instead of failing silently, so the UI can tell the farmer to install the
/// voice rather than leaving them tapping a button that does nothing.
class SpeechService extends ChangeNotifier {
  SpeechService({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  bool _speaking = false;
  bool _lastLanguageAvailable = true;
  bool _initialised = false;

  bool get speaking => _speaking;

  /// False when the last [speak] call asked for a locale the phone's TTS
  /// engine does not have installed.
  bool get lastLanguageAvailable => _lastLanguageAvailable;

  Future<void> _ensureInit() async {
    if (_initialised) return;
    _initialised = true;

    // A slightly slower rate than default: field testing of agricultural
    // voice apps consistently finds default TTS speed too fast for
    // instructions people are following with their hands.
    await _tts.setSpeechRate(0.45);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    await _tts.awaitSpeakCompletion(true);

    _tts.setCompletionHandler(() {
      _speaking = false;
      notifyListeners();
    });
    _tts.setCancelHandler(() {
      _speaking = false;
      notifyListeners();
    });
    _tts.setErrorHandler((dynamic _) {
      _speaking = false;
      notifyListeners();
    });
  }

  /// Speaks [text] in [ttsLocale] (a BCP-47 tag such as `hi-IN`).
  ///
  /// Any already-playing speech is stopped first, so tapping the speaker
  /// twice does not stack two voices on top of each other.
  Future<void> speak(String text, {required String ttsLocale}) async {
    if (text.trim().isEmpty) return;
    await _ensureInit();
    await stop();

    try {
      final dynamic available = await _tts.isLanguageAvailable(ttsLocale);
      _lastLanguageAvailable = available == true;
      if (_lastLanguageAvailable) {
        await _tts.setLanguage(ttsLocale);
      }
    } catch (e) {
      // Some engines throw rather than returning false. Treat that the same
      // way and fall through: speaking in the default voice is better than
      // not speaking at all.
      debugPrint('SpeechService: language check failed ($e)');
      _lastLanguageAvailable = false;
    }

    _speaking = true;
    notifyListeners();

    try {
      await _tts.speak(text);
    } catch (e) {
      debugPrint('SpeechService: speak failed ($e)');
    } finally {
      _speaking = false;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('SpeechService: stop failed ($e)');
    }
    if (_speaking) {
      _speaking = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }
}
