import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/utils/buddy_help.dart';

/// Opens [uri] in another app; false when nothing can.
typedef UriLauncher = Future<bool> Function(Uri uri);

Future<bool> _launch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

/// D6: the Buddy help sheet of one main tab: its Q&As, Read aloud
/// (foreground only) and Contact us.
class BuddyHelpViewModel extends ChangeNotifier {
  BuddyHelpViewModel({
    required this.screen,
    required this._voice,
    required this._device,
    UriLauncher? launch,
  }) : _launchUri = launch ?? _launch;

  final HelpScreen screen;
  final BuddyVoiceRepository _voice;
  final DeviceInfoService _device;
  final UriLauncher _launchUri;

  bool _speaking = false;
  bool _open = true;
  String? _message;

  List<HelpQa> get items => BuddyHelp.forScreen(screen);

  /// Read aloud was started and not stopped.
  bool get speaking => _speaking;

  /// A one-time message for a snack bar (no voice, no email app).
  String? takeMessage() {
    final String? m = _message;
    _message = null;
    return m;
  }

  /// Read aloud, or Stop reading. [inFront] is asked right before speaking.
  Future<void> toggleRead({bool Function()? inFront}) async {
    if (_speaking) return stop();
    _speaking = true;
    notifyListeners();
    final VoiceOutcome outcome = await _voice.speakText(
      BuddyHelp.spokenText(screen),
      stillWanted: () => _open && _speaking && (inFront?.call() ?? true),
    );
    if (outcome == VoiceOutcome.spoken) return;
    _speaking = false;
    if (outcome == VoiceOutcome.noVoice) _message = BuddyHelp.noVoice;
    if (_open) notifyListeners();
  }

  /// Stops reading (Stop, the sheet closing, or the app leaving the front).
  Future<void> stop() async {
    final bool was = _speaking;
    _speaking = false;
    await _voice.stop();
    if (was && _open) notifyListeners();
  }

  /// An email to [BuddyHelp.contactEmail] with the app version only.
  Future<void> contact() async {
    String version = 'unknown';
    try {
      final DeviceInfo info = await _device.read();
      version = info.appVersion;
    } on Object {
      // Sent without a version.
    }
    final bool opened = await _launchUri(BuddyHelp.contactUri(version));
    if (!opened && _open) {
      _message = BuddyHelp.noEmailApp;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _open = false;
    unawaited(_voice.stop());
    super.dispose();
  }
}
