import 'package:flutter/services.dart';

/// Whether the phone is muted (silent or vibrate) or in Do Not Disturb
/// (P1d). Reads Android's ringer mode and interruption filter; no
/// permission.
abstract interface class SoundModeService {
  Future<bool> isSilenced();
}

class PlatformSoundModeService implements SoundModeService {
  static const MethodChannel _channel = MethodChannel('furkeeper/sound_mode');

  /// `AudioManager.RINGER_MODE_NORMAL`.
  static const int ringerNormal = 2;

  /// `NotificationManager.INTERRUPTION_FILTER_ALL` (DND off). Every other
  /// value, `INTERRUPTION_FILTER_UNKNOWN` (0) included, counts as DND.
  static const int filterAll = 1;

  /// Fails closed: only a normal ringer with DND known to be off is
  /// "not silenced". Unknown, missing or an error → silenced.
  static bool silencedFrom(Object? answer) {
    if (answer is! Map) return true;
    final Object? ringer = answer['ringerMode'];
    final Object? filter = answer['interruptionFilter'];
    return ringer != ringerNormal || filter != filterAll;
  }

  @override
  Future<bool> isSilenced() async {
    try {
      return silencedFrom(await _channel.invokeMethod<Object?>('soundMode'));
    } on Object {
      return true;
    }
  }
}
