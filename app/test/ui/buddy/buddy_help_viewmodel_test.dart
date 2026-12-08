import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/ui/buddy/buddy_help_viewmodel.dart';
import 'package:furkeeper/utils/buddy_help.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_report_service.dart';
import '../../helpers/fake_voice.dart';

class _Setup {
  _Setup({bool offlineVoice = true, bool emailApp = true}) {
    tts = FakeTtsService(offlineVoice: offlineVoice);
    vm = BuddyHelpViewModel(
      screen: HelpScreen.vets,
      voice: BuddyVoiceRepository(
        prefs: FakeLocalPrefsService(),
        tts: tts,
        sound: FakeSoundModeService(silenced: true),
      ),
      device: FakeDeviceInfoService(
        const DeviceInfo(
          appVersion: '1.0.0 (7)',
          androidVersion: '14',
          model: 'Pixel 8',
        ),
      ),
      launch: (uri) async {
        launched.add(uri);
        return emailApp;
      },
    );
  }

  late final FakeTtsService tts;
  late final BuddyHelpViewModel vm;
  final List<Uri> launched = [];
}

void main() {
  test('Read aloud speaks the Q&As (even on silent: the user asked)', () async {
    final _Setup s = _Setup();
    await s.vm.toggleRead();
    expect(s.tts.spoken.single, BuddyHelp.spokenText(HelpScreen.vets));
    expect(s.vm.speaking, isTrue);
    await s.vm.toggleRead();
    expect(s.vm.speaking, isFalse);
    expect(s.tts.stops, 1);
    s.vm.dispose();
  });

  test('closing the sheet stops reading', () async {
    final _Setup s = _Setup();
    await s.vm.toggleRead();
    s.vm.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(s.tts.stops, greaterThanOrEqualTo(1));
  });

  test('not in front right before speaking: nothing is said', () async {
    final _Setup s = _Setup();
    await s.vm.toggleRead(inFront: () => false);
    expect(s.tts.spoken, isEmpty);
    expect(s.vm.speaking, isFalse);
    s.vm.dispose();
  });

  test('no offline voice: a message, nothing said', () async {
    final _Setup s = _Setup(offlineVoice: false);
    await s.vm.toggleRead();
    expect(s.tts.spoken, isEmpty);
    expect(s.vm.takeMessage(), BuddyHelp.noVoice);
    expect(s.vm.takeMessage(), isNull);
    s.vm.dispose();
  });

  test('Contact us: the email carries the app version only', () async {
    final _Setup s = _Setup();
    await s.vm.contact();
    final Uri uri = s.launched.single;
    expect(uri, BuddyHelp.contactUri('1.0.0 (7)'));
    final String text = Uri.decodeFull(uri.toString());
    expect(text, isNot(contains('Pixel')));
    expect(text, isNot(contains('Android')));
    s.vm.dispose();
  });

  test('no email app: a message with the address', () async {
    final _Setup s = _Setup(emailApp: false);
    await s.vm.contact();
    expect(s.vm.takeMessage(), BuddyHelp.noEmailApp);
    s.vm.dispose();
  });
}
