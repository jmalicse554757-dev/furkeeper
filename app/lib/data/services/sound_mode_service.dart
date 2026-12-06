import 'package:flutter/services.dart';

/// Whether the phone is muted (silent or vibrate) or in Do Not Disturb
/// (P1d). Reads Android's ringer mode and interruption filter; no
/// permission.
abstract interface class SoundModeService {
  Future<bool> isSilenced();
}

class PlatformSoundModeService implements SoundModeService {
  static const MethodChannel _channel = MethodChannel('furkeeper/sound_mode');

  /// Unknown (error, other platform) counts as silenced: never speak by
  /// mistake.
  @override
  Future<bool> isSilenced() async {
    try {
      return await _channel.invokeMethod<bool>('isSilenced') ?? true;
    } on Object {
      return true;
    }
  }
}
