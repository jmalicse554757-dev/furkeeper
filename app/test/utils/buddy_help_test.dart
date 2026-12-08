import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/buddy_help.dart';

void main() {
  test('3-5 Q&As for every main tab', () {
    for (final HelpScreen screen in HelpScreen.values) {
      expect(
        BuddyHelp.forScreen(screen).length,
        inInclusiveRange(3, 5),
        reason: '$screen',
      );
    }
  });

  test('the right questions per screen', () {
    List<String> qs(HelpScreen s) => [
      for (final HelpQa qa in BuddyHelp.forScreen(s)) qa.question,
    ];
    expect(qs(HelpScreen.vets), contains('What does Verified mean?'));
    expect(qs(HelpScreen.vets), contains('What is SOS 24/7?'));
    expect(qs(HelpScreen.home), contains('When do reminders come?'));
    expect(qs(HelpScreen.pets), contains('How do I add a record?'));
    expect(qs(HelpScreen.profile), contains('How do I delete my account?'));
    // No screen repeats another's questions.
    final List<String> all = [for (final s in HelpScreen.values) ...qs(s)];
    expect(all.toSet().length, all.length);
  });

  test('BR-42: no medical advice or doses anywhere', () {
    final RegExp medical = RegExp(
      r'\b(mg|ml|dose|doses|dosage|tablet|give your pet|treat)\b',
      caseSensitive: false,
    );
    for (final HelpScreen s in HelpScreen.values) {
      for (final HelpQa qa in BuddyHelp.forScreen(s)) {
        expect(
          medical.hasMatch('${qa.question} ${qa.answer}'),
          isFalse,
          reason: qa.question,
        );
      }
      expect(BuddyHelp.spokenText(s), endsWith('${BuddyHelp.emergency}.'));
    }
  });

  test('Contact us: an email with the app version only', () {
    final Uri uri = BuddyHelp.contactUri('1.0.0 (7)');
    expect(uri.scheme, 'mailto');
    expect(uri.path, 'furkeeper6@gmail.com');
    final Map<String, String> q = uri.queryParameters;
    expect(q.keys, unorderedEquals(['subject', 'body']));
    expect(q['subject'], 'FurKeeper help');
    expect(q['body']!.trim(), 'App version: 1.0.0 (7)');
    // Spaces as %20 (mail apps show "+" literally).
    expect(uri.toString(), isNot(contains('+')));
  });
}
