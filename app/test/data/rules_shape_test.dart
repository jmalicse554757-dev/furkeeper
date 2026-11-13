import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/consent_choices.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';

/// Reads the real firebase/firestore.rules, so the app's write shapes and
/// the Rules can't drift apart without a failing test.
final String _rules = File('../firebase/firestore.rules').readAsStringSync();

/// The list inside the first `<prefix>.hasOnly([...])` after [anchor].
Set<String> _hasOnlyAfter(String anchor, String prefix) {
  final int start = _rules.indexOf(anchor);
  expect(start, isNot(-1), reason: 'anchor "$anchor" not found in Rules');
  final RegExp list = RegExp(
    '${RegExp.escape(prefix)}\\s*\\.hasOnly\\(\\[([^\\]]*)\\]\\)',
  );
  final Match match = list.firstMatch(_rules.substring(start))!;
  return RegExp(r"'([^']+)'")
      .allMatches(match.group(1)!)
      .map((m) => m.group(1)!)
      .toSet();
}

void main() {
  test('kBasePolicyVersion matches the Rules consent id format', () {
    final String pattern = RegExp(r"version\.matches\('([^']+)'\)")
        .firstMatch(_rules)!
        .group(1)!;
    expect(RegExp(pattern).hasMatch(kBasePolicyVersion), isTrue);
  });

  test('a new user doc has exactly the Rules keys', () {
    final Map<String, Object?> user = newUserToMap(
      name: 'Ana',
      email: 'ana@example.com',
      policyVersion: kBasePolicyVersion,
      settings: const UserSettings(),
    );
    // The service adds createdAt as a server timestamp.
    expect({
      ...user.keys,
      UserFields.createdAt,
    }, _hasOnlyAfter('function validUser', 'd.keys()'));
  });

  test('settings have exactly the Rules keys', () {
    expect(
      settingsToMap(const UserSettings()).keys.toSet(),
      _hasOnlyAfter('function validSettings', 's.keys()'),
    );
  });

  test('a consent doc has exactly the Rules keys', () {
    final Map<String, Object?> consent = consentToMap(
      const ConsentChoices(
        terms: true,
        dataProcessing: true,
        crash: false,
        tips: false,
      ),
    );
    // The service adds acceptedAt as a server timestamp.
    expect(
      {...consent.keys, ConsentFields.acceptedAt},
      _hasOnlyAfter(
        'match /consents/{version}',
        'request.resource.data.keys()',
      ),
    );
  });

  test('an acceptPolicy update only touches keys the Rules allow', () {
    final Set<String> allowed = _hasOnlyAfter(
      'allow update: if isOwner(uid)',
      'affectedKeys()',
    );
    // UserRepositoryFirestore.acceptPolicy sends {policyVersion} only.
    expect(allowed, containsAll(<String>{UserFields.policyVersion}));
    expect(allowed, isNot(contains(UserFields.email)));
    expect(allowed, isNot(contains(UserFields.createdAt)));
  });
}
