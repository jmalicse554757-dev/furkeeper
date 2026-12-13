import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/consent_choices.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/record/record_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/record_validators.dart';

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
    // The service adds createdAt as a server timestamp; the pet repository
    // adds petCount + lastPetId later (BR-07); Edit profile adds phone +
    // city and Delete account adds deletionRequestedAt (M10).
    expect({
      ...user.keys,
      UserFields.createdAt,
      UserFields.petCount,
      UserFields.lastPetId,
      UserFields.phone,
      UserFields.city,
      UserFields.deletionRequestedAt,
    }, _hasOnlyAfter('function validUser', 'd.keys()'));
  });

  test('a new user doc has no pet counter (Rules deny it at sign-up)', () {
    final Map<String, Object?> user = newUserToMap(
      name: 'Ana',
      email: 'ana@example.com',
      policyVersion: kBasePolicyVersion,
      settings: const UserSettings(),
    );
    expect(user.keys, isNot(contains(UserFields.petCount)));
    expect(user.keys, isNot(contains(UserFields.lastPetId)));
    expect(user.keys, isNot(contains(UserFields.deletionRequestedAt)));
    expect(
      _rules,
      contains(
        "!request.resource.data.keys().hasAny(['petCount', 'lastPetId', "
        "'deletionRequestedAt'])",
      ),
    );
  });

  test('the pet counter update touches only petCount and lastPetId', () {
    // The second branch of the users update rule.
    expect(_hasOnlyAfter('|| (request.resource.data.diff', 'affectedKeys()'), {
      UserFields.petCount,
      UserFields.lastPetId,
    });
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
    // The pet counter has its own update branch (BR-07).
    expect(allowed, isNot(contains(UserFields.petCount)));
    expect(allowed, isNot(contains(UserFields.lastPetId)));
  });

  group('pets (validPet)', () {
    // "Other" so otherSpecies is part of the written shape (it is only
    // saved for Other); this must line up with the Rules key list.
    const PetDraft full = PetDraft(
      name: 'Kaido',
      species: Species.other,
      otherSpecies: 'Guinea pig',
      breed: 'Aspin',
      motherBreed: 'Shih Tzu',
      fatherBreed: 'Aspin',
      sex: Sex.male,
      weightKg: 12.5,
      allergies: 'Chicken',
    );

    /// The list inside the first `d.keys().<method>([...])` of validPet.
    Set<String> keysRule(String method) {
      final String body = _rules.substring(_rules.indexOf('function validPet'));
      final Match match = RegExp(
        r'd\.keys\(\)\s*\.' + method + r'\(\[([^\]]*)\]\)',
      ).firstMatch(body)!;
      return RegExp(r"'([^']+)'")
          .allMatches(match.group(1)!)
          .map((m) => m.group(1)!)
          .toSet();
    }

    /// The list after `d.<field> in [...]` in validPet.
    Set<String> valuesRule(String field) {
      final String body = _rules.substring(_rules.indexOf('function validPet'));
      final Match match = RegExp(r'd\.' + field + r' in \[([^\]]*)\]')
          .firstMatch(body)!;
      return RegExp(r"'([^']+)'")
          .allMatches(match.group(1)!)
          .map((m) => m.group(1)!)
          .toSet();
    }

    test('a full new pet + server keys == the Rules keys', () {
      final Map<String, Object?> pet = newPetToMap(
        full.copyWith(birthday: DateTime(2023, 3, 14)),
      );
      // The service adds createdAt/updatedAt; setPassedAway adds
      // passedAwayAt.
      expect({
        ...pet.keys,
        PetFields.createdAt,
        PetFields.updatedAt,
        PetFields.passedAwayAt,
      }, keysRule('hasOnly'));
    });

    test('a minimal new pet has every required key', () {
      final Map<String, Object?> pet = newPetToMap(
        const PetDraft(name: 'Muning', species: Species.cat),
      );
      expect({
        ...pet.keys,
        PetFields.createdAt,
        PetFields.updatedAt,
      }, containsAll(keysRule('hasAll')));
    });

    test('every optional form field is allowed by the Rules', () {
      expect(keysRule('hasOnly'), containsAll(PetFields.optional));
    });

    test('species and sex lists match the Rules', () {
      expect(Species.values.map((s) => s.wire).toSet(), valuesRule('species'));
      expect(Sex.values.map((s) => s.wire).toSet(), valuesRule('sex'));
    });

    test('text and weight limits match the Rules', () {
      expect(_rules, contains('d.name.size() <= ${PetLimits.name}'));
      expect(
        _rules,
        contains("optText(d, 'otherSpecies', ${PetLimits.otherSpecies})"),
      );
      expect(_rules, contains("optText(d, 'breed', ${PetLimits.breed})"));
      expect(_rules, contains("optText(d, 'motherBreed', ${PetLimits.breed})"));
      expect(_rules, contains("optText(d, 'fatherBreed', ${PetLimits.breed})"));
      expect(
        _rules,
        contains("optText(d, 'allergies', ${PetLimits.allergies})"),
      );
      expect(_rules, contains('d.weightKg >= ${PetLimits.minWeightKg}'));
      expect(
        _rules,
        contains('d.weightKg <= ${PetLimits.maxWeightKg.toStringAsFixed(0)}'),
      );
    });
  });

  group('records (validRecord)', () {
    String body() => _rules.substring(_rules.indexOf('function validRecord'));

    Set<String> quoted(String list) =>
        RegExp(r"'([^']+)'").allMatches(list).map((m) => m.group(1)!).toSet();

    Set<String> keysRule(String method) => quoted(
      RegExp(r'd\.keys\(\)\s*\.' + method + r'\(\[([^\]]*)\]\)')
          .firstMatch(body())!
          .group(1)!,
    );

    final RecordDraft full = RecordDraft(
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      dateGiven: DateTime(2026, 11, 2),
      nextDue: DateTime(2027, 11, 2),
      product: 'Rabisin',
      lotNo: 'L-1',
      clinicName: 'Clinic',
      vetName: 'Dr. A',
      notes: 'Fine',
      weightKg: 12,
      suggested: true, // M12: only stored when true
    );

    test('a full new record + server keys == the Rules keys', () {
      expect({
        ...newRecordToMap(full).keys,
        RecordFields.doneAt,
        RecordFields.createdAt,
        RecordFields.updatedAt,
      }, keysRule('hasOnly'));
    });

    test('a minimal record has every required key', () {
      final Map<String, Object?> map = newRecordToMap(
        RecordDraft(
          type: RecordType.deworming,
          title: 'Deworming',
          dateGiven: DateTime(2026, 11, 2),
        ),
      );
      expect({
        ...map.keys,
        RecordFields.createdAt,
        RecordFields.updatedAt,
      }, containsAll(keysRule('hasAll')));
    });

    test('every optional form field is allowed', () {
      expect(keysRule('hasOnly'), containsAll(RecordFields.optional));
    });

    test('type list and remind keys match the Rules', () {
      expect(
        RecordType.values.map((t) => t.wire).toSet(),
        quoted(
          RegExp(r'd\.type in \[([^\]]*)\]').firstMatch(body())!.group(1)!,
        ),
      );
      expect(_hasOnlyAfter('function validRemind', 'r.keys()'), {
        RecordFields.remindD3,
        RecordFields.remindD1,
        RecordFields.remindD0,
      });
    });

    test('text limits match the Rules', () {
      expect(body(), contains('d.title.size() <= ${RecordLimits.title}'));
      expect(
        body(),
        contains("optText(d, 'product', ${RecordLimits.product})"),
      );
      expect(body(), contains("optText(d, 'lotNo', ${RecordLimits.lotNo})"));
      expect(
        body(),
        contains("optText(d, 'clinicName', ${RecordLimits.clinicName})"),
      );
      expect(
        body(),
        contains("optText(d, 'vetName', ${RecordLimits.vetName})"),
      );
      expect(body(), contains("optText(d, 'notes', ${RecordLimits.notes})"));
    });
  });
}
