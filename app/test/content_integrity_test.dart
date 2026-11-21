import 'package:ekboond_app/l10n/app_strings.dart';
import 'package:ekboond_app/l10n/guide_content.dart';
import 'package:ekboond_app/models/scan_record.dart';
import 'package:ekboond_app/models/weed_species.dart';
import 'package:ekboond_app/models/weedicide.dart';
import 'package:flutter_test/flutter_test.dart';

/// These tests exist because the most likely way this app breaks is not a
/// crash but silent content drift: a key added in English and forgotten in
/// Telugu, a species id typo'd in two places, a saved record that stops
/// loading after a field is added. All three fail quietly in front of a
/// farmer. Here they fail loudly in CI instead.
void main() {
  group('translations', () {
    test('every language has every English key', () {
      final Set<String> english = AppStrings.englishKeys.toSet();

      for (final AppLanguage language in AppLanguage.supported) {
        final Set<String> keys = AppStrings.table(language.code).keys.toSet();
        final Set<String> missing = english.difference(keys);
        final Set<String> extra = keys.difference(english);

        expect(
          missing,
          isEmpty,
          reason: '${language.englishName} is missing keys: $missing',
        );
        expect(
          extra,
          isEmpty,
          reason: '${language.englishName} has keys English does not: $extra',
        );
      }
    });

    test('no translation is left empty', () {
      for (final AppLanguage language in AppLanguage.supported) {
        AppStrings.table(language.code).forEach((String key, String value) {
          expect(
            value.trim(),
            isNotEmpty,
            reason: '${language.englishName} has an empty value for "$key"',
          );
        });
      }
    });

    test('every guide topic title resolves to a real string key', () {
      for (final GuideTopic topic in GuideTopic.all) {
        expect(
          AppStrings.englishKeys.contains(topic.titleKey),
          isTrue,
          reason: 'Guide topic "${topic.id}" points at an unknown key '
              '"${topic.titleKey}"',
        );
      }
    });

    test('every guide topic has steps in every language', () {
      for (final GuideTopic topic in GuideTopic.all) {
        final int englishCount = topic.stepsFor('en').length;
        expect(englishCount, greaterThan(0),
            reason: '${topic.id} has no English steps');

        for (final AppLanguage language in AppLanguage.supported) {
          expect(
            topic.steps.containsKey(language.code),
            isTrue,
            reason: '${topic.id} has no ${language.englishName} steps',
          );
          expect(
            topic.stepsFor(language.code).length,
            englishCount,
            reason: '${topic.id} has a different number of steps in '
                '${language.englishName} than in English',
          );
        }
      }
    });

    test('no translated string contains the wrong script', () {
      // Devanagari and Telugu blocks must not bleed into each other - an
      // easy copy-paste mistake that is invisible to a non-reader.
      final RegExp devanagari = RegExp(r'[ऀ-ॿ]');
      final RegExp telugu = RegExp(r'[ఀ-౿]');
      // Kannada is U+0C80..U+0CFF, immediately after the Telugu block, so
      // the two are a copy-paste away from each other and look similar at a
      // glance to anyone who reads neither.
      final RegExp kannada = RegExp(r'[ಀ-೿]');

      void check(String languageCode, String where, String value) {
        if (languageCode == 'te') {
          expect(
            devanagari.hasMatch(value),
            isFalse,
            reason: 'Telugu text in $where contains Devanagari: "$value"',
          );
          expect(
            kannada.hasMatch(value),
            isFalse,
            reason: 'Telugu text in $where contains Kannada: "$value"',
          );
        }
        if (languageCode == 'kn') {
          expect(
            devanagari.hasMatch(value),
            isFalse,
            reason: 'Kannada text in $where contains Devanagari: "$value"',
          );
          expect(
            telugu.hasMatch(value),
            isFalse,
            reason: 'Kannada text in $where contains Telugu: "$value"',
          );
        }
        if (languageCode == 'hi' || languageCode == 'mr') {
          expect(
            telugu.hasMatch(value),
            isFalse,
            reason: '$languageCode text in $where contains Telugu: "$value"',
          );
          expect(
            kannada.hasMatch(value),
            isFalse,
            reason: '$languageCode text in $where contains Kannada: "$value"',
          );
        }
      }

      for (final AppLanguage language in AppLanguage.supported) {
        AppStrings.table(language.code).forEach((String key, String value) {
          check(language.code, 'app_strings[$key]', value);
        });
        for (final GuideTopic topic in GuideTopic.all) {
          for (final String step in topic.stepsFor(language.code)) {
            check(language.code, 'guide[${topic.id}]', step);
          }
        }
        for (final WeedSpecies species in WeedSpecies.all) {
          final String? name = species.names[language.code];
          if (name != null) check(language.code, 'species[${species.id}]', name);
        }
      }
    });
  });

  group('species vocabulary', () {
    test('ids are unique', () {
      final List<String> ids =
          WeedSpecies.all.map((WeedSpecies s) => s.id).toList();
      expect(ids.length, ids.toSet().length,
          reason: 'Duplicate species id in WeedSpecies.all');
    });

    test('the unknown and crop sentinels exist', () {
      expect(WeedSpecies.allIds, contains(WeedSpecies.unknownId));
      expect(WeedSpecies.allIds, contains(WeedSpecies.cropId));
    });

    test('an unrecognised id degrades to unknown instead of throwing', () {
      expect(WeedSpecies.byId('something_from_a_future_model').id,
          WeedSpecies.unknownId);
    });

    test('modelClasses are contiguous 0..15 in dataset order', () {
      final List<WeedSpecies> classes = WeedSpecies.modelClasses;
      expect(classes.length, 16,
          reason: 'MH-Weed16 has 16 species; labels.txt must match');
      for (int i = 0; i < classes.length; i++) {
        expect(classes[i].datasetIndex, i,
            reason: 'Model index $i is ${classes[i].id} with datasetIndex '
                '${classes[i].datasetIndex}. Reordering WeedSpecies.all '
                'silently relabels every photo already collected.');
      }
    });

    test('byModelIndex is in range and safe outside it', () {
      expect(WeedSpecies.byModelIndex(0).id, 'commelina_benghalensis');
      expect(WeedSpecies.byModelIndex(15).id, 'boerhavia_diffusa');
      expect(WeedSpecies.byModelIndex(16).id, WeedSpecies.unknownId);
      expect(WeedSpecies.byModelIndex(-1).id, WeedSpecies.unknownId);
    });

    test('the sentinels carry no dataset index', () {
      expect(WeedSpecies.byId(WeedSpecies.unknownId).datasetIndex, isNull);
      expect(WeedSpecies.byId(WeedSpecies.cropId).datasetIndex, isNull);
    });

    test('every species has a name in every language', () {
      for (final WeedSpecies species in WeedSpecies.all) {
        for (final AppLanguage language in AppLanguage.supported) {
          expect(
            species.names[language.code]?.trim().isNotEmpty ?? false,
            isTrue,
            reason: '${species.id} has no ${language.englishName} name',
          );
        }
      }
    });
  });

  group('ScanRecord', () {
    test('survives a round trip through JSON', () {
      final ScanRecord original = ScanRecord(
        id: '123_000001',
        imageFileName: '123_000001.jpg',
        capturedAt: DateTime(2026, 11, 12, 9, 41),
        labelId: 'cyperus_rotundus',
        predictedLabelId: 'chenopodium_album',
        predictedConfidence: 0.62,
        farmerConfirmed: false,
        modelVersion: 'placeholder-v0',
        cropName: 'Wheat',
      );

      final ScanRecord? restored = ScanRecord.tryFromJson(original.toJson());

      expect(restored, isNotNull);
      expect(restored!.id, original.id);
      expect(restored.labelId, original.labelId);
      expect(restored.predictedLabelId, original.predictedLabelId);
      expect(restored.predictedConfidence, original.predictedConfidence);
      expect(restored.farmerConfirmed, original.farmerConfirmed);
      expect(restored.modelVersion, original.modelVersion);
      expect(restored.cropName, original.cropName);
      expect(restored.capturedAt, original.capturedAt);
    });

    test('loads a record written by an older build with fewer fields', () {
      final ScanRecord? restored = ScanRecord.tryFromJson(<String, dynamic>{
        'id': 'old',
        'imageFileName': 'old.jpg',
        'capturedAt': '2026-01-01T00:00:00.000',
      });

      expect(restored, isNotNull);
      expect(restored!.labelId, 'unknown');
      expect(restored.modelVersion, 'unknown');
      expect(restored.uploaded, isFalse);
    });

    test('rejects a row with no usable identity rather than guessing', () {
      expect(ScanRecord.tryFromJson(<String, dynamic>{'id': 'x'}), isNull);
      expect(
        ScanRecord.tryFromJson(<String, dynamic>{
          'id': 'x',
          'imageFileName': 'x.jpg',
          'capturedAt': 'not a date',
        }),
        isNull,
      );
    });
  });

  group('weedicide advice', () {
    test('every entry points at a real weed species', () {
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        expect(
          WeedSpecies.allIds,
          contains(advice.weedId),
          reason: 'Weedicide entry for "${advice.weedId}" names a species '
              'that does not exist in WeedSpecies.all',
        );
      }
    });

    test('every string key on an entry resolves', () {
      final Set<String> keys = AppStrings.englishKeys.toSet();
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        expect(keys, contains(advice.cropNameKey),
            reason: '${advice.cropNameKey} is not a string key');
        expect(keys, contains(advice.timingKey),
            reason: '${advice.timingKey} is not a string key');
        final String? mix = advice.mixNoteKey;
        if (mix != null) {
          expect(keys, contains(mix), reason: '$mix is not a string key');
        }
      }
    });

    test('no dose field is left blank', () {
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        for (final String field in <String>[
          advice.product,
          advice.soldAs,
          advice.dosePerAcre,
          advice.dosePerLitre,
          advice.dosePerTank,
          advice.waterPerAcre,
        ]) {
          expect(field.trim(), isNotEmpty,
              reason: '${advice.weedId}/${advice.cropNameKey} has an empty '
                  'dose field');
        }
      }
    });

    test('aliases are lowercase and long enough to be safe', () {
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        for (final String alias in advice.cropAliases) {
          expect(alias, alias.toLowerCase(),
              reason: 'Alias "$alias" is not lowercase, so it can never '
                  'match - the crop name is lowercased before matching');
          expect(alias.trim(), alias,
              reason: 'Alias "$alias" has surrounding whitespace');
          // Two is the floor, not three: matching is per word, and an
          // alias under four characters is equality-only, which is safe at
          // any length. Several Indic crop names are genuinely two
          // characters - Marathi "ऊस" is sugarcane - and dropping them
          // would leave those farmers with no match at all.
          expect(
            alias.replaceAll(' ', '').length,
            greaterThanOrEqualTo(2),
            reason: 'Alias "$alias" is too short to match safely',
          );
        }
      }
    });

    test('no alias maps the same weed to two different crops', () {
      // The thing that makes this file dangerous is an alias quietly
      // claimed by two crops: the answer would then depend on declaration
      // order, and the losing crop gets another crop's chemical.
      final Map<String, String> seen = <String, String>{};
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        for (final String alias in advice.cropAliases) {
          final String key = '${advice.weedId}|$alias';
          final String? owner = seen[key];
          expect(
            owner,
            anyOf(isNull, advice.cropNameKey),
            reason: 'Alias "$alias" is claimed by both $owner and '
                '${advice.cropNameKey} for ${advice.weedId}',
          );
          seen[key] = advice.cropNameKey;
        }
      }
    });

    test('an unset crop asks for the crop instead of guessing', () {
      for (final String? crop in <String?>[null, '', '   ']) {
        expect(
          WeedicideAdvice.lookUp(
            weedId: 'chenopodium_album',
            cropName: crop,
          ).status,
          WeedicideStatus.noCropSet,
          reason: 'A crop of ${crop == null ? 'null' : '"$crop"'} must not '
              'produce a recommendation',
        );
      }
    });

    test('a weed with no reviewed entry says so', () {
      final WeedicideResult result = WeedicideAdvice.lookUp(
        weedId: 'cyperus_rotundus',
        cropName: 'Wheat',
      );
      expect(result.status, WeedicideStatus.noneForWeed);
      expect(result.advice, isNull);
    });

    test('a crop with no reviewed entry says so', () {
      // Keep this list to crops the table genuinely does not cover. Adding
      // a crop to WeedicideAdvice.all means removing it from here - this
      // test caught exactly that when maize, sugarcane and potato were
      // added.
      for (final String crop in <String>[
        'paddy',
        'banana',
        'coffee',
        'brinjal',
      ]) {
        expect(
          WeedicideAdvice.lookUp(
            weedId: 'chenopodium_album',
            cropName: crop,
          ).status,
          WeedicideStatus.noneForCrop,
          reason: '"$crop" has no reviewed entry and must not fall back to '
              'another crop\'s chemical',
        );
      }
    });

    test('a look-alike crop name does not borrow another crop\'s chemical',
        () {
      // Regression: substring matching gave turmeric the red-gram entry
      // ("tur") and bottle gourd the black-gram entry ("urd").
      for (final String crop in <String>[
        'turmeric',
        'bottle gourd',
        'ridge gourd',
      ]) {
        expect(
          WeedicideAdvice.lookUp(
            weedId: 'chenopodium_album',
            cropName: crop,
          ).status,
          WeedicideStatus.noneForCrop,
          reason: '"$crop" must not match a pulse alias',
        );
      }
    });

    test('the crop the farmer typed picks the right chemical', () {
      void check(String crop, String expectedProduct, String expectedCropKey) {
        final WeedicideResult result = WeedicideAdvice.lookUp(
          weedId: 'chenopodium_album',
          cropName: crop,
        );
        expect(result.status, WeedicideStatus.found,
            reason: '"$crop" did not match any entry');
        expect(result.advice!.product, expectedProduct,
            reason: '"$crop" got the wrong chemical');
        expect(result.advice!.cropNameKey, expectedCropKey,
            reason: '"$crop" matched the wrong crop');
      }

      // Wheat and soybean are the pair that makes this feature necessary:
      // metsulfuron on a soybean field kills the soybean.
      check('Wheat', 'Metsulfuron-methyl 20% WP', 'crop_wheat');
      check('गेहूँ', 'Metsulfuron-methyl 20% WP', 'crop_wheat');
      check('ಗೋಧಿ', 'Metsulfuron-methyl 20% WP', 'crop_wheat');
      check('Soybean', 'Imazethapyr 10% SL', 'crop_soybean');
      check('soyabean kharif', 'Imazethapyr 10% SL', 'crop_soybean');
      check('ಸೋಯಾಬೀನ್', 'Imazethapyr 10% SL', 'crop_soybean');
      check('tur dal', 'Imazethapyr 10% SL', 'crop_pulses');
      check('urad', 'Imazethapyr 10% SL', 'crop_pulses');
    });

    test('a near-miss crop name is excluded, not matched', () {
      // "Sweet potato" contains "potato" but metribuzin is not registered
      // for it.
      for (final String crop in <String>[
        'sweet potato',
        'Sweet Potato',
        'shakarkandi',
        'रताळे',
      ]) {
        expect(
          WeedicideAdvice.lookUp(
            weedId: 'chenopodium_album',
            cropName: crop,
          ).status,
          WeedicideStatus.noneForCrop,
          reason: '"$crop" must not be treated as potato',
        );
      }
    });

    test('every exclusion is lowercase and actually blocks its own entry',
        () {
      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        for (final String no in advice.cropExclusions) {
          expect(no, no.toLowerCase(),
              reason: 'Exclusion "$no" is not lowercase, so it can never '
                  'fire - the crop name is lowercased before matching');
          expect(
            WeedicideAdvice.lookUp(
              weedId: advice.weedId,
              cropName: no,
            ).advice?.cropNameKey,
            isNot(advice.cropNameKey),
            reason: 'Exclusion "$no" did not stop ${advice.cropNameKey}',
          );
        }
      }
    });

    test('the newer crops resolve to their own chemical', () {
      void check(String crop, String expectedProduct, String expectedCropKey) {
        final WeedicideResult result = WeedicideAdvice.lookUp(
          weedId: 'chenopodium_album',
          cropName: crop,
        );
        expect(result.status, WeedicideStatus.found,
            reason: '"$crop" did not match any entry');
        expect(result.advice!.product, expectedProduct);
        expect(result.advice!.cropNameKey, expectedCropKey);
      }

      check('Maize', 'Atrazine 50% WP', 'crop_maize');
      check('Cotton', 'Pendimethalin 30% EC', 'crop_cotton');
      check('कपास', 'Pendimethalin 30% EC', 'crop_cotton');
      check('Onion', 'Pendimethalin 30% EC', 'crop_onion');
      check('ಈರುಳ್ಳಿ', 'Pendimethalin 30% EC', 'crop_onion');
      check('mustard', 'Pendimethalin 30% EC', 'crop_mustard');
      check('chana', 'Pendimethalin 30% EC', 'crop_chickpea');
      check('mirchi', 'Pendimethalin 30% EC', 'crop_chilli');
      check('corn', 'Atrazine 50% WP', 'crop_maize');
      check('ಮೆಕ್ಕೆಜೋಳ', 'Atrazine 50% WP', 'crop_maize');
      check('Sugarcane', 'Atrazine 50% WP', 'crop_sugarcane');
      check('ऊस', 'Atrazine 50% WP', 'crop_sugarcane');
      check('ಕಬ್ಬು', 'Atrazine 50% WP', 'crop_sugarcane');
      check('Potato', 'Metribuzin 70% WP', 'crop_potato');
      check('आलू', 'Metribuzin 70% WP', 'crop_potato');
    });

    test('a weed with entries always has a table to fall back on', () {
      // The no-crop and unknown-crop cards list every row for the weed
      // instead of telling the farmer to ask someone else. If that list
      // were ever empty the card would be a blank box.
      for (final WeedicideStatus status in <WeedicideStatus>[
        WeedicideStatus.noCropSet,
        WeedicideStatus.noneForCrop,
      ]) {
        final WeedicideResult result = WeedicideAdvice.lookUp(
          weedId: 'chenopodium_album',
          cropName: status == WeedicideStatus.noCropSet ? null : 'banana',
        );
        expect(result.status, status);
        expect(
          WeedicideAdvice.all
              .where((WeedicideAdvice a) => a.weedId == 'chenopodium_album'),
          isNotEmpty,
          reason: 'The $status card would render an empty crop table',
        );
      }
    });

    test('the longest alias wins, not the first declared', () {
      // "mungfali" (groundnut) also starts with "mung" (green gram).
      final WeedicideResult result = WeedicideAdvice.lookUp(
        weedId: 'chenopodium_album',
        cropName: 'mungfali',
      );
      expect(result.status, WeedicideStatus.found);
      expect(result.advice!.cropNameKey, 'crop_groundnut');
    });

    test('the per-tank dose is the per-litre dose times fifteen', () {
      // The three figures on the card are derived from each other, so a
      // typo in one is catchable. Only entries whose figures are plain
      // numbers are checked; ranges carry a "to" and are skipped.
      double? single(String value) {
        final RegExp number = RegExp(r'^([0-9]*\.?[0-9]+)\s');
        final Match? m = number.firstMatch(value.trim());
        if (m == null || value.contains(' to ')) return null;
        return double.tryParse(m.group(1)!);
      }

      for (final WeedicideAdvice advice in WeedicideAdvice.all) {
        final double? perLitre = single(advice.dosePerLitre);
        final double? perTank = single(advice.dosePerTank);
        if (perLitre == null || perTank == null) continue;
        expect(
          perTank,
          closeTo(perLitre * 15, 0.051),
          reason: '${advice.cropNameKey}: ${advice.dosePerTank} per 15 L '
              'tank does not follow from ${advice.dosePerLitre} per litre',
        );
      }
    });
  });

}
