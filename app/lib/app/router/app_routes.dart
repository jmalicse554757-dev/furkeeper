/// Every route path. Nested routes are noted; the rest are full paths.
abstract final class AppPaths {
  static const String splash = '/splash';
  static const String welcome = '/welcome';
  static const String signUp = '/sign-up';
  static const String consent = '/consent';
  static const String logIn = '/log-in';
  static const String forgotPassword = '/forgot-password';

  static const String home = '/home';
  static const String pets = '/pets';

  /// Relative: nested under [pets].
  static const String petDetails = ':${AppRouteParams.petId}';
  static const String vets = '/vets';
  static const String profile = '/profile';

  static const String addPet = '/add-pet';

  /// Full screen, outside the tabs. petId is a random id, never a name.
  static const String editPet = '/edit-pet/:${AppRouteParams.petId}';
  static const String addRecord = '/add-record';
  static const String recordDetails =
      '/records/:${AppRouteParams.petId}/:${AppRouteParams.recordId}';
  static const String shareRecord = '$recordDetails/share';

  /// D8: a pet's birthday celebration (from Home or the reminder).
  static const String petBirthday = '/birthday/:${AppRouteParams.petId}';
  static const String clinicDetails = '/clinics/:${AppRouteParams.clinicId}';
  static const String allowNotifications = '/allow-notifications';
  static const String allowLocation = '/allow-location';
  static const String notifications = '/notifications';
  static const String chooseBuddy = '/buddies';
  static const String buddyPlayground = '/buddies/playground';
  static const String reportProblem = '/report-problem';
  static const String myReports = '/my-reports';
  static const String sendFeedback = '/send-feedback';
  static const String editProfile = '/edit-profile';
  static const String privacyData = '/privacy-data';
  static const String deleteAccount = '/delete-account';
  static const String guide = '/guide';
  static const String guideArticle = '/guide/:${AppRouteParams.articleId}';
  static const String legalTerms = '/legal/terms';
  static const String legalPrivacy = '/legal/privacy';

  // Debug builds only.
  static const String gallery = '/dev/gallery';
  static const String themePreview = '/dev/theme';
}

/// Every route name, for `goNamed` and `pushNamed`.
abstract final class AppRouteNames {
  static const String splash = 'splash';
  static const String welcome = 'welcome';
  static const String signUp = 'signUp';
  static const String consent = 'consent';
  static const String logIn = 'logIn';
  static const String forgotPassword = 'forgotPassword';
  static const String home = 'home';
  static const String pets = 'pets';
  static const String petDetails = 'petDetails';
  static const String vets = 'vets';
  static const String profile = 'profile';
  static const String addPet = 'addPet';
  static const String editPet = 'editPet';
  static const String addRecord = 'addRecord';
  static const String recordDetails = 'recordDetails';
  static const String shareRecord = 'shareRecord';
  static const String petBirthday = 'petBirthday';
  static const String clinicDetails = 'clinicDetails';
  static const String allowNotifications = 'allowNotifications';
  static const String allowLocation = 'allowLocation';
  static const String notifications = 'notifications';
  static const String chooseBuddy = 'chooseBuddy';
  static const String buddyPlayground = 'buddyPlayground';
  static const String reportProblem = 'reportProblem';
  static const String myReports = 'myReports';
  static const String sendFeedback = 'sendFeedback';
  static const String editProfile = 'editProfile';
  static const String privacyData = 'privacyData';
  static const String deleteAccount = 'deleteAccount';
  static const String guide = 'guide';
  static const String guideArticle = 'guideArticle';
  static const String legalTerms = 'legalTerms';
  static const String legalPrivacy = 'legalPrivacy';
  static const String gallery = 'gallery';
  static const String themePreview = 'themePreview';
}

/// Path parameter keys.
abstract final class AppRouteParams {
  static const String petId = 'petId';
  static const String recordId = 'recordId';

  /// Add record's query: `?pet=<id>&record=<id>&type=<wire>` (random ids,
  /// never names; kept after an app restart, unlike `extra`).
  static const String petQuery = 'pet';
  static const String recordQuery = 'record';
  static const String typeQuery = 'type';

  /// A preset title ("Anti-rabies" from the BR-15 row), never the
  /// user's own text: the form ignores anything that isn't one of its
  /// quick picks.
  static const String titleQuery = 'title';
  static const String clinicId = 'clinicId';
  static const String articleId = 'articleId';
}
