import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/sound_mode_service.dart';
import 'package:furkeeper/data/services/tts_service.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Why the Buddy did or didn't speak.
enum VoiceOutcome {
  spoken,
  off,
  noBuddy,
  quietHours,
  silenced,
  noVoice,
  failed,

  /// The app left the front (or the screen closed) before speaking.
  cancelled,
}

/// "Buddy speaks my reminders" (P1d). The switch is kept on this phone
/// (speaking is a phone thing, like the Tips switch), off by default.
/// Speaks only the generic reminder text the notification shows (F11), only
/// when asked from a screen in front (never in the background), and stays
/// quiet in quiet hours (BR-18), on silent/vibrate, in Do Not Disturb, with
/// "None" as the Buddy, or without an offline voice.
class BuddyVoiceRepository {
  BuddyVoiceRepository({
    required this._prefs,
    required this._tts,
    required this._sound,
  });

  final LocalPrefsService _prefs;
  final TtsService _tts;
  final SoundModeService _sound;

  static const String voiceOnKey = 'buddy.voiceOn';

  /// Exactly the notification's words.
  static const String spokenText = reminderNoticeBody;

  Future<bool> voiceOn() async {
    try {
      return await _prefs.getBool(voiceOnKey) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> setVoiceOn(bool on) async {
    try {
      await _prefs.setBool(voiceOnKey, on);
    } on Object {
      // Not saved: the switch shows the old value next time.
    }
  }

  /// Speaks the reminder if every rule allows it.
  ///
  /// [stillWanted] is asked after the lookups, right before speaking: false
  /// (the app went to the background meanwhile) → nothing is said.
  Future<VoiceOutcome> speakReminder({
    required DateTime now,
    UserSettings? settings,
    bool Function()? stillWanted,
  }) async {
    try {
      if (!await voiceOn()) return VoiceOutcome.off;
      if (BuddyChoice.isHidden(settings?.buddy)) return VoiceOutcome.noBuddy;
      if (BuddyMood.isQuiet(now, settings)) return VoiceOutcome.quietHours;
      if (await _sound.isSilenced()) return VoiceOutcome.silenced;
      if (!await _tts.hasOfflineVoice()) return VoiceOutcome.noVoice;
      if (stillWanted != null && !stillWanted()) return VoiceOutcome.cancelled;
      await _tts.speak(spokenText);
      return VoiceOutcome.spoken;
    } on Object {
      return VoiceOutcome.failed;
    }
  }

  /// D6 Read aloud: the user asked, so only an offline voice is needed
  /// (no switch, no network). [stillWanted] is asked right before speaking:
  /// false (the sheet closed or the app left the front) → nothing is said.
  Future<VoiceOutcome> speakText(
    String text, {
    bool Function()? stillWanted,
  }) async {
    try {
      if (!await _tts.hasOfflineVoice()) return VoiceOutcome.noVoice;
      if (stillWanted != null && !stillWanted()) return VoiceOutcome.cancelled;
      await _tts.speak(text);
      return VoiceOutcome.spoken;
    } on Object {
      return VoiceOutcome.failed;
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } on Object {
      // Nothing to stop.
    }
  }
}
