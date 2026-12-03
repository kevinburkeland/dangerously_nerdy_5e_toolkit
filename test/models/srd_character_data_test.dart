import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_backgrounds_library.dart';

void main() {
  group('SRD Character Libraries Tests', () {
    test(
        'SrdFeatsLibrary contains only the Grappler feat under strict SRD compliance',
        () {
      final allFeats = SrdFeatsLibrary.allFeats;
      expect(allFeats.length, equals(1));
      expect(allFeats.first.name, equals('Grappler'));
      expect(allFeats.first.id.slug, equals('grappler'));

      final originFeats = SrdFeatsLibrary.getOriginFeats();
      expect(originFeats, isEmpty);

      final generalFeats = SrdFeatsLibrary.getGeneralFeats();
      expect(generalFeats.length, equals(1));
      expect(generalFeats.first.name, equals('Grappler'));

      final findBySlug = SrdFeatsLibrary.findBySlug('grappler');
      expect(findBySlug, isNotNull);
      expect(findBySlug!.name, equals('Grappler'));
    });

    test(
        'SrdClassesLibrary contains all 12 SRD classes with valid progression rules',
        () {
      final classes = SrdClassesLibrary.allClasses;
      expect(classes.length, 12);

      final fighter = SrdClassesLibrary.findBySlug('fighter');
      expect(fighter, isNotNull);
      expect(fighter!.hitDie, 'd10');
      expect(fighter.savingThrows, containsAll(['Strength', 'Constitution']));
      expect(fighter.armorProficiencies, contains('All Armor'));

      final wizard = SrdClassesLibrary.findBySlug('wizard');
      expect(wizard, isNotNull);
      expect(wizard!.hitDie, 'd6');
      expect(wizard.savingThrows, containsAll(['Intelligence', 'Wisdom']));
      expect(wizard.spellcastingAbility, 'Intelligence');

      final rogue = SrdClassesLibrary.findBySlug('rogue');
      expect(rogue, isNotNull);
      expect(rogue!.hitDie, 'd8');
      expect(rogue.savingThrows, containsAll(['Dexterity', 'Intelligence']));
    });

    test('SrdSpeciesLibrary contains core SRD species with traits', () {
      final species = SrdSpeciesLibrary.allSpecies;
      expect(species.length, greaterThanOrEqualTo(9));
      expect(species.any((s) => s.id.slug == 'custom-lineage'), isFalse);

      final human = SrdSpeciesLibrary.findBySlug('human');
      expect(human, isNotNull);
      expect(human!.speed, '30 ft.');

      final elf = SrdSpeciesLibrary.findBySlug('elf');
      expect(elf, isNotNull);
      expect(elf!.customProperties['hasDarkvision'], isTrue);
      expect(elf.subraces.length, greaterThanOrEqualTo(2));

      final dwarf = SrdSpeciesLibrary.findBySlug('dwarf');
      expect(dwarf, isNotNull);
      expect(dwarf!.customProperties['poisonResistance'], isTrue);
    });

    test(
        'SrdBackgroundsLibrary contains only the Acolyte background under strict SRD compliance',
        () {
      final bgs = SrdBackgroundsLibrary.allBackgrounds;
      expect(bgs.length, equals(1));

      final acolyte = SrdBackgroundsLibrary.findBySlug('acolyte');
      expect(acolyte, isNotNull);
      expect(acolyte!.name, equals('Acolyte'));
      expect(acolyte.skillProficiencies, containsAll(['Insight', 'Religion']));

      expect(SrdBackgroundsLibrary.findBySlug('soldier'), isNull);
      expect(SrdBackgroundsLibrary.findBySlug('criminal'), isNull);
    });
  });
}
