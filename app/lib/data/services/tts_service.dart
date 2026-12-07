import 'package:flutter_tts/flutter_tts.dart';

/// The phone's text-to-speech (P1d, flutter_tts). Offline voices only: a
/// voice that needs the network is never used.
abstract interface class TtsService {
  /// An English voice is installed on the phone and needs no network.
  Future<bool> hasOfflineVoice();

  /// Speaks [text] with that offline voice.
  Future<void> speak(String text);

  Future<void> stop();
}

class FlutterTtsService implements TtsService {
  FlutterTtsService([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  /// Android's `TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED`.
  static const String _notInstalled = 'notInstalled';

  Future<Map<String, String>?> _offlineVoice() async {
    final Object? voices = await _tts.getVoices;
    if (voices is! List) return null;
    for (final Object? v in voices) {
      if (v is! Map) continue;
      final String locale = '${v['locale'] ?? ''}'.toLowerCase();
      final bool english = locale.startsWith('en');
      final bool offline = '${v['network_required']}' == '0';
      final bool installed = !'${v['features'] ?? ''}'.contains(_notInstalled);
      if (english && offline && installed) {
        return {'name': '${v['name']}', 'locale': '${v['locale']}'};
      }
    }
    return null;
  }

  @override
  Future<bool> hasOfflineVoice() async => await _offlineVoice() != null;

  @override
  Future<void> speak(String text) async {
    final Map<String, String>? voice = await _offlineVoice();
    if (voice == null) return;
    await _tts.setVoice(voice);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}
