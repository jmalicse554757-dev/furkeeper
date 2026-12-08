// D6: the Buddy help sheet's text. Static, in the app (no network, no AI).
// How-to answers only: never medical advice or medicine doses (BR-42).

/// The main tab a help sheet is opened from.
enum HelpScreen { home, pets, vets, profile }

/// One question and its short answer.
class HelpQa {
  const HelpQa(this.question, this.answer);

  final String question;
  final String answer;
}

abstract final class BuddyHelp {
  static const String title = 'Need a hand?';

  /// Ends every sheet; opens Vets with SOS on.
  static const String emergency = 'For emergencies, call a vet now';

  static const String contactLabel = 'Contact us';
  static const String contactEmail = 'furkeeper6@gmail.com';
  static const String readAloudLabel = 'Read aloud';
  static const String stopLabel = 'Stop reading';
  static const String noVoice =
      "Reading aloud needs an offline voice on this phone (Settings → "
      'Text-to-speech).';
  static const String noEmailApp =
      'No email app found. Write to us at '
      '$contactEmail.';

  /// 3–5 per screen.
  static List<HelpQa> forScreen(HelpScreen screen) => switch (screen) {
    HelpScreen.home => const [
      HelpQa(
        'What is Next up?',
        'The care item due soonest for your pets. Tap Done when it is '
            'finished and FurKeeper plans the next one.',
      ),
      HelpQa(
        'When do reminders come?',
        '3 days before, 1 day before and on the due day, at your reminder '
            'time. Quiet hours move them to the morning.',
      ),
      HelpQa(
        "Why don't I get reminders?",
        'Check that FurKeeper may show notifications in your phone '
            'settings, and that the record has a next due date.',
      ),
      HelpQa(
        'What does the red SOS pill do?',
        'It opens Vets with clinics open 24/7 first.',
      ),
    ],
    HelpScreen.pets => const [
      HelpQa(
        'How do I add a record?',
        'Open a pet and tap +. Pick the type and the date given. Add the '
            'next due date from your vet to get reminders.',
      ),
      HelpQa(
        'What is the Anti-rabies row?',
        'Rabies vaccination is required by law in the Philippines. Add the '
            'record from your pet\'s vet booklet.',
      ),
      HelpQa(
        'Where are my pet photos kept?',
        'Only on this phone. They are not uploaded.',
      ),
      HelpQa(
        'What does Move to memorial do?',
        'It keeps the pet\'s records and stops all its reminders.',
      ),
    ],
    HelpScreen.vets => const [
      HelpQa(
        'What does Verified mean?',
        'FurKeeper has checked that clinic\'s details. The others come from '
            'OpenStreetMap and may be out of date, so call first.',
      ),
      HelpQa(
        'What is SOS 24/7?',
        'It shows clinics marked open 24/7, verified ones first, by '
            'distance. Call before you go.',
      ),
      HelpQa(
        'A clinic is missing or wrong?',
        'Tell us with Contact us below, and we will check it.',
      ),
      HelpQa(
        'Can I search another place?',
        'Yes. Tap the area pill under the search box and pick a city.',
      ),
    ],
    HelpScreen.profile => const [
      HelpQa(
        'How do I change reminder times?',
        'Open Reminders. Set your reminder time and quiet hours.',
      ),
      HelpQa(
        'How do I change or hide my Buddy?',
        'Open Your Buddy. Pick another one, or None to hide it.',
      ),
      HelpQa(
        'How do I get a copy of my data?',
        'Open Privacy and your data, then Download a copy.',
      ),
      HelpQa(
        'How do I delete my account?',
        'Open Privacy and your data, then Delete my account. You have 30 '
            'days to change your mind by logging in again.',
      ),
    ],
  };

  /// What Read aloud says: the questions and answers, then the emergency
  /// line.
  static String spokenText(HelpScreen screen) => [
    for (final HelpQa qa in forScreen(screen)) '${qa.question} ${qa.answer}',
    '$emergency.',
  ].join(' ');

  /// The Contact us email: the app version only, no personal data (no
  /// name, email, pets or device id).
  static Uri contactUri(String appVersion) => Uri(
    scheme: 'mailto',
    path: contactEmail,
    query: _query({
      'subject': 'FurKeeper help',
      'body': 'App version: $appVersion\n\n',
    }),
  );

  // Uri(queryParameters:) writes spaces as "+", which mail apps show.
  static String _query(Map<String, String> params) => params.entries
      .map(
        (e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
      )
      .join('&');
}
