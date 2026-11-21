/// Which weedicide to spray on a weed the app has just identified.
///
/// WHY THIS IS KEYED ON THE CROP, NOT ONLY ON THE WEED
///
/// The same weed has opposite answers in different crops. Chenopodium album
/// is controlled by metsulfuron-methyl in wheat and by imazethapyr in
/// soybean - and metsulfuron sprayed on a soybean field kills the soybean.
/// A single fixed recommendation per weed would therefore be a crop-killing
/// bug, not a missing feature. So every entry carries the crop it is
/// registered for, and when the farmer's crop is unknown or unmatched the
/// app says so instead of guessing.
///
/// SOURCES AND REVIEW STATUS
///
/// Doses below are converted from the CIB&RC-registered per-hectare rates on
/// Indian product labels (1 ha = 2.47 acre) and cross-checked against
/// manufacturer label pages:
///
///   Imazethapyr 10% SL        - soybean 400 ml/acre, groundnut 400-600
///                               ml/acre, min 200 L water/acre, early
///                               post-emergence 15-20 DAS.
///   Metsulfuron-methyl 20% WP - wheat 8 g/acre (CIB 20 g/ha), 200-300 L
///                               water/acre, 25-35 DAS.
///   Atrazine 50% WP           - maize 400-800 g/acre, sugarcane 800-1600
///                               g/acre, 200 L water/acre, pre-emergence.
///                               Soil-type dependent and unsafe on light
///                               sandy soil, hence the note on both rows.
///   Metribuzin 70% WP         - potato 300 g/acre in 300-400 L water,
///                               3-4 days after planting.
///   Pendimethalin 30% EC      - cotton 1-1.5 L/acre, onion 0.75-1 L/acre,
///                               chilli / mustard / chickpea 1 L/acre, in
///                               200-250 L water. PRE-emergence only: it
///                               stops weed seed germinating and does
///                               nothing to a weed already standing, which
///                               the timing string says out loud.
///
/// Atrazine is restricted in Kerala. Nothing in the app knows where the
/// phone is, so that restriction is not enforced anywhere - another reason
/// the card tells the farmer to confirm with a dealer before buying.
///
/// NOT YET REVIEWED BY AN AGRONOMIST. Before any field use, every row here
/// must be checked against the current label by someone qualified, and the
/// per-litre figures re-derived for the water volume the Ek Boond module
/// actually delivers. The numbers are self-consistent (dose/acre divided by
/// water/acre gives the per-litre figure, times 15 gives the tank figure),
/// but self-consistent is not the same as correct for a given field.
///
/// Only Chenopodium album is covered so far. Every other species returns
/// `WeedicideStatus.noneForWeed`, which the UI states plainly rather than
/// hiding.
library;

/// What the lookup could establish. The UI renders a different card for each
/// case: silence would be read as "nothing to spray".
enum WeedicideStatus {
  /// The farmer has not set a crop, so the question cannot be answered.
  noCropSet,

  /// No reviewed entry exists for this weed in any crop yet.
  noneForWeed,

  /// This weed has entries, but none for the crop the farmer has set.
  noneForCrop,

  /// A reviewed entry matched.
  found,
}

class WeedicideResult {
  const WeedicideResult._(this.status, [this.advice]);

  final WeedicideStatus status;
  final WeedicideAdvice? advice;

  static const WeedicideResult noCropSet =
      WeedicideResult._(WeedicideStatus.noCropSet);
  static const WeedicideResult noneForWeed =
      WeedicideResult._(WeedicideStatus.noneForWeed);
  static const WeedicideResult noneForCrop =
      WeedicideResult._(WeedicideStatus.noneForCrop);

  factory WeedicideResult.found(WeedicideAdvice advice) =>
      WeedicideResult._(WeedicideStatus.found, advice);
}

class WeedicideAdvice {
  const WeedicideAdvice({
    required this.weedId,
    required this.cropNameKey,
    required this.cropAliases,
    this.cropExclusions = const <String>[],
    required this.product,
    required this.soldAs,
    required this.dosePerAcre,
    required this.dosePerLitre,
    required this.dosePerTank,
    required this.waterPerAcre,
    required this.timingKey,
    this.mixNoteKey,
  });

  /// Matches a `WeedSpecies.id`.
  final String weedId;

  /// Key into AppStrings for the crop name, so the card reads in the
  /// farmer's language.
  final String cropNameKey;

  /// Lowercase strings matched against whatever the farmer typed into
  /// "My crop". Includes the common spellings in each supported language,
  /// because the crop field is free text, not a picker.
  ///
  /// Matched per word, never as a bare substring. Substring matching looked
  /// fine until the false positives showed up: "turmeric" contains "tur"
  /// (red gram) and "bottle gourd" contains "urd" (black gram), so a
  /// turmeric grower would have been handed a pulse herbicide. Short
  /// aliases (3 characters) must therefore match a whole word; longer ones
  /// may match the start of one, which is what lets the Kannada and Telugu
  /// names survive their case endings.
  final List<String> cropAliases;

  /// Crop names that must NOT match this entry even though they contain a
  /// matching word. "Sweet potato" is not potato: metribuzin is registered
  /// for potato and would otherwise have been handed to a sweet potato
  /// grower on the strength of the second word.
  ///
  /// Checked before the aliases, so an exclusion always wins.
  final List<String> cropExclusions;

  /// Active ingredient and formulation, as printed on the pack. Deliberately
  /// not translated - Indian pesticide labels print this in Latin script in
  /// every state, and a transliterated chemical name is how a farmer buys
  /// the wrong thing.
  final String product;

  /// A few brand names the same chemical is sold under, to help at the shop.
  final String soldAs;

  final String dosePerAcre;
  final String dosePerLitre;
  final String dosePerTank;
  final String waterPerAcre;

  /// Key into AppStrings for when to spray.
  final String timingKey;

  /// Key into AppStrings for an extra mixing instruction, where the
  /// per-litre dose is too small to measure out directly.
  final String? mixNoteKey;

  static const List<WeedicideAdvice> all = <WeedicideAdvice>[
    // --- Chenopodium album (lambsquarters / bathua) ---
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_soybean',
      cropAliases: <String>[
        'soybean',
        'soyabean',
        'soya',
        'soy bean',
        'सोयाबीन',
        'सोयाबिन',
        'సోయాబీన్',
        'ಸೋಯಾಬೀನ್',
      ],
      product: 'Imazethapyr 10% SL',
      soldAs: 'Pursuit, Passport, Selector, Stigma',
      dosePerAcre: '400 ml',
      dosePerLitre: '2 ml',
      dosePerTank: '30 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_soybean',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_groundnut',
      cropAliases: <String>[
        'groundnut',
        'ground nut',
        'peanut',
        'mungfali',
        'moongfali',
        'मूँगफली',
        'मूंगफली',
        'भुईमूग',
        'వేరుశనగ',
        'ಕಡಲೆಕಾಯಿ',
      ],
      product: 'Imazethapyr 10% SL',
      soldAs: 'Pursuit, Passport, Selector, Stigma',
      dosePerAcre: '400 to 600 ml',
      dosePerLitre: '2 to 3 ml',
      dosePerTank: '30 to 45 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_groundnut',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_pulses',
      cropAliases: <String>[
        'urad',
        'urd',
        'black gram',
        'moong',
        'mung',
        'green gram',
        'arhar',
        'tur',
        'tuvar',
        'toor',
        'red gram',
        'pigeon pea',
        'उड़द',
        'मूँग',
        'मूंग',
        'अरहर',
        'उडीद',
        'तूर',
        'मूग',
        'మినుము',
        'పెసర',
        'కంది',
        'ಉದ್ದು',
        'ಹೆಸರು',
        'ತೊಗರಿ',
      ],
      product: 'Imazethapyr 10% SL',
      soldAs: 'Pursuit, Passport, Selector, Stigma',
      dosePerAcre: '400 ml',
      dosePerLitre: '2 ml',
      dosePerTank: '30 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_pulses',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_wheat',
      cropAliases: <String>[
        'wheat',
        'gehu',
        'gehun',
        'gahu',
        'गेहूँ',
        'गेहूं',
        'गहू',
        'గోధుమ',
        'ಗೋಧಿ',
      ],
      product: 'Metsulfuron-methyl 20% WP',
      soldAs: 'Algrip, Weedgrip Plus, Makoto',
      dosePerAcre: '8 g',
      dosePerLitre: '0.04 g',
      dosePerTank: '0.6 g',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_wheat',
      // 0.6 g cannot be weighed in a field. The note gives the stock
      // solution method instead.
      mixNoteKey: 'wd_mix_metsulfuron',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_maize',
      cropAliases: <String>[
        'maize',
        'corn',
        'makka',
        'makai',
        'मक्का',
        'मका',
        'మొక్కజొన్న',
        'ಮೆಕ್ಕೆಜೋಳ',
      ],
      product: 'Atrazine 50% WP',
      soldAs: 'Atrataf, Strike, Circinus',
      dosePerAcre: '400 to 800 g',
      dosePerLitre: '2 to 4 g',
      dosePerTank: '30 to 60 g',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_maize',
      mixNoteKey: 'wd_note_atrazine',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_sugarcane',
      cropAliases: <String>[
        'sugarcane',
        'sugar cane',
        'ganna',
        'गन्ना',
        'ऊस',
        'చెరకు',
        'ಕಬ್ಬು',
      ],
      product: 'Atrazine 50% WP',
      soldAs: 'Atrataf, Strike, Circinus',
      dosePerAcre: '800 to 1600 g',
      dosePerLitre: '4 to 8 g',
      dosePerTank: '60 to 120 g',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_sugarcane',
      mixNoteKey: 'wd_note_atrazine',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_potato',
      cropAliases: <String>[
        'potato',
        'aloo',
        'alu',
        'batata',
        'आलू',
        'बटाटा',
        'బంగాళాదుంప',
        'ಆಲೂಗಡ್ಡೆ',
      ],
      cropExclusions: <String>[
        'sweet potato',
        'sweetpotato',
        'shakarkandi',
        'sakarkand',
        'शकरकंद',
        'रताळे',
        'ratala',
        'చిలగడదుంప',
        'ಸಿಹಿ ಗೆಣಸು',
        'genasu',
      ],
      product: 'Metribuzin 70% WP',
      soldAs: 'Sencor, Barrier, Matin',
      dosePerAcre: '300 g',
      dosePerLitre: '0.75 to 1 g',
      dosePerTank: '11 to 15 g',
      waterPerAcre: '300 to 400 L',
      timingKey: 'wd_timing_potato',
    ),
    // --- Pendimethalin crops. One chemical, one broad label: pre-emergence
    // only, so the timing string says plainly that it will not touch a weed
    // that is already standing. A farmer who sprays it on a visible weed
    // and sees nothing happen will not trust the app again. ---
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_cotton',
      cropAliases: <String>[
        'cotton',
        'kapas',
        'कपास',
        'कापूस',
        'పత్తి',
        'ಹತ್ತಿ',
      ],
      product: 'Pendimethalin 30% EC',
      soldAs: 'Stomp, Dhanutop, Penda-30',
      dosePerAcre: '1 to 1.5 L',
      dosePerLitre: '5 to 7.5 ml',
      dosePerTank: '75 to 113 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_pendimethalin',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_onion',
      cropAliases: <String>[
        'onion',
        'pyaz',
        'kanda',
        'प्याज',
        'प्याज़',
        'कांदा',
        'ఉల్లి',
        'ಈರುಳ್ಳಿ',
      ],
      product: 'Pendimethalin 30% EC',
      soldAs: 'Stomp, Dhanutop, Penda-30',
      dosePerAcre: '0.75 to 1 L',
      dosePerLitre: '3 to 4 ml',
      dosePerTank: '45 to 60 ml',
      waterPerAcre: '250 L',
      timingKey: 'wd_timing_pendimethalin_transplant',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_chilli',
      cropAliases: <String>[
        'chilli',
        'chili',
        'chillies',
        'mirch',
        'mirchi',
        'मिर्च',
        'मिरची',
        'మిర్చి',
        'ಮೆಣಸಿನಕಾಯಿ',
      ],
      product: 'Pendimethalin 30% EC',
      soldAs: 'Stomp, Dhanutop, Penda-30',
      dosePerAcre: '1 L',
      dosePerLitre: '5 ml',
      dosePerTank: '75 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_pendimethalin_transplant',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_mustard',
      cropAliases: <String>[
        'mustard',
        'sarson',
        'rapeseed',
        'सरसों',
        'मोहरी',
        'ఆవాలు',
        'ಸಾಸಿವೆ',
      ],
      product: 'Pendimethalin 30% EC',
      soldAs: 'Stomp, Dhanutop, Penda-30',
      dosePerAcre: '1 L',
      dosePerLitre: '5 ml',
      dosePerTank: '75 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_pendimethalin',
    ),
    WeedicideAdvice(
      weedId: 'chenopodium_album',
      cropNameKey: 'crop_chickpea',
      cropAliases: <String>[
        'chickpea',
        'chick pea',
        'chana',
        'channa',
        'bengal gram',
        'harbhara',
        'चना',
        'हरभरा',
        'శనగ',
        'ಕಡಲೆ',
      ],
      product: 'Pendimethalin 30% EC',
      soldAs: 'Stomp, Dhanutop, Penda-30',
      dosePerAcre: '1 L',
      dosePerLitre: '5 ml',
      dosePerTank: '75 ml',
      waterPerAcre: '200 L',
      timingKey: 'wd_timing_pendimethalin',
    ),
  ];

  /// Looks up advice for [weedId] given the free-text [cropName] the farmer
  /// typed in "My crop".
  ///
  /// Never guesses. An unset or unmatched crop returns a status the UI turns
  /// into an instruction, not an empty card.
  ///
  /// Where several aliases match, the longest wins rather than the first in
  /// the list. "mungfali" (groundnut) also starts with "mung" (green gram),
  /// and the answer must not depend on which entry happens to be declared
  /// first.
  static WeedicideResult lookUp({
    required String weedId,
    required String? cropName,
  }) {
    final List<WeedicideAdvice> forWeed =
        all.where((WeedicideAdvice a) => a.weedId == weedId).toList();
    if (forWeed.isEmpty) return WeedicideResult.noneForWeed;

    final List<String> words = tokenise(cropName);
    if (words.isEmpty) return WeedicideResult.noCropSet;

    WeedicideAdvice? best;
    int bestLength = 0;
    for (final WeedicideAdvice advice in forWeed) {
      final bool excluded = advice.cropExclusions
          .any((String no) => matchLength(words, no) > 0);
      if (excluded) continue;

      for (final String alias in advice.cropAliases) {
        final int length = matchLength(words, alias);
        if (length > bestLength) {
          bestLength = length;
          best = advice;
        }
      }
    }

    if (best == null) return WeedicideResult.noneForCrop;
    return WeedicideResult.found(best);
  }

  /// Splits what the farmer typed into lowercase words.
  ///
  /// The separator class is written out rather than using \p{L}, so the
  /// behaviour does not depend on Unicode property support in the Dart
  /// version doing the build. Devanagari, Telugu and Kannada words are
  /// space-separated like Latin ones, so this is enough.
  static List<String> tokenise(String? value) {
    if (value == null) return const <String>[];
    return value
        .toLowerCase()
        .split(RegExp(r'[\s,.;:/\\|()\[\]{}_+*"\x27-]+'))
        .where((String word) => word.isNotEmpty)
        .toList();
  }

  /// The length of [alias] when it matches [words], otherwise 0. Longer
  /// matches are stronger, which is how `lookUp` breaks ties.
  static int matchLength(List<String> words, String alias) {
    if (alias.contains(' ')) {
      // A multi-word alias has to appear as consecutive words.
      final String joined = ' ${words.join(' ')} ';
      return joined.contains(' $alias ') ? alias.length : 0;
    }
    for (final String word in words) {
      if (word == alias) return alias.length;
      if (alias.length >= 4 && word.startsWith(alias)) return alias.length;
    }
    return 0;
  }
}
