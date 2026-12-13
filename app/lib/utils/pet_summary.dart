import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/utils/age_text.dart';

// Short lines about a pet (prototype v2). Missing parts are skipped, never
// shown as blanks.

/// "12 kg", "3.5 kg" (no trailing ".0").
String weightText(double kg) {
  final String number = kg == kg.roundToDouble()
      ? kg.toStringAsFixed(0)
      : kg.toString();
  return '$number kg';
}

/// My pets: "Cat · Persian" (just "Cat" without a breed). For "Other" the
/// typed-in kind shows in place of "Other".
String speciesBreedLine(Pet pet) => [pet.speciesLabel, ?pet.breed].join(' · ');

/// My pets: "2 yrs 2 mos · 3.5 kg"; null when both are unknown.
String? ageWeightLine(Pet pet, DateTime now) {
  final double? kg = pet.weightKg;
  final List<String> parts = [
    ?ageText(pet.birthday, now),
    if (kg != null) weightText(kg),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Pet details: "Aspin · Male · 2 yrs 2 mos". Without a breed the species
/// is shown instead, so the line is never just "Male".
String detailsLine(Pet pet, DateTime now) => [
  pet.breed ?? pet.speciesLabel,
  ?pet.sex?.label,
  ?ageText(pet.birthday, now),
].join(' · ');

/// What TalkBack reads for a My pets card.
String petCardLabel(Pet pet) => pet.passedAway
    ? '${pet.name}, in loving memory'
    : '${pet.name}, ${pet.speciesLabel}, view details';
