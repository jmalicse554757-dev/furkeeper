import 'package:furkeeper/data/services/local_prefs_service.dart';

/// Buddy tips (BR-28), kept on this phone only: the "Tips for new users"
/// switch (default on) and which screens already showed their tip. Not
/// `settings.tips`: that is the BR-34 "tips by email" consent.
class BuddyTipsRepository {
  BuddyTipsRepository({required this._prefs});

  final LocalPrefsService _prefs;

  static const String tipsOnKey = 'buddy.tipsOn';
  static const String seenKey = 'buddy.tipsSeen';

  Future<bool> tipsOn() async {
    try {
      return await _prefs.getBool(tipsOnKey) ?? true;
    } on Object {
      return true;
    }
  }

  Future<void> setTipsOn(bool on) async {
    try {
      await _prefs.setBool(tipsOnKey, on);
    } on Object {
      // Not saved: the switch shows the old value next time.
    }
  }

  /// True when the tip for [screen] should show now: tips on and not seen.
  Future<bool> shouldShow(String screen) async {
    if (!await tipsOn()) return false;
    return !(await _seen()).contains(screen);
  }

  /// BR-28: a tip shows at most once per screen.
  Future<void> markSeen(String screen) async {
    final Set<String> seen = await _seen();
    if (!seen.add(screen)) return;
    try {
      await _prefs.setStringList(seenKey, seen.toList()..sort());
    } on Object {
      // Not saved: the tip may show once more.
    }
  }

  Future<Set<String>> _seen() async {
    try {
      return {...?await _prefs.getStringList(seenKey)};
    } on Object {
      return {};
    }
  }
}
