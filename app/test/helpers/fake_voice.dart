import 'dart:async';

import 'package:furkeeper/data/services/sound_mode_service.dart';
import 'package:furkeeper/data/services/tts_service.dart';

/// [TtsService] that records what it would say.
class FakeTtsService implements TtsService {
  FakeTtsService({this.offlineVoice = true});

  bool offlineVoice;
  final List<String> spoken = [];
  int stops = 0;

  /// When set, the voice lookup waits for it (a slow engine).
  Completer<void>? lookupGate;

  @override
  Future<bool> hasOfflineVoice() async {
    await lookupGate?.future;
    return offlineVoice;
  }

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async => stops++;
}

/// [SoundModeService] with a settable answer.
class FakeSoundModeService implements SoundModeService {
  FakeSoundModeService({this.silenced = false});

  bool silenced;

  @override
  Future<bool> isSilenced() async => silenced;
}
