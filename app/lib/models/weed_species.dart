/// The label vocabulary: the 16 species of the MH-Weed16 dataset, plus two
/// sentinels the farmer can choose.
///
/// The ids and their ORDER are not arbitrary. Indices 0-15 are exactly the
/// class indices of MH-Weed16 (Shinde & Attar, COEP Technological University
/// Pune), so the model's raw output index maps straight onto this list with
/// no lookup table to get out of sync. `TfliteWeedDetector` asserts on that
/// alignment at load time, and `labels.txt` shipped beside the model must
/// match it line for line.
///
/// Do not reorder this list. Appending a new species is safe; inserting one
/// silently relabels every photo already collected.
///
/// Source: Shinde, S. & Attar, V. (2025), "An Indian annotated weed dataset
/// for computer vision tasks in precision farming", Data in Brief.
/// Dataset: doi:10.17632/d3n3mgjjbv.2 (CC BY 4.0)
class WeedSpecies {
  const WeedSpecies({
    required this.id,
    required this.scientificName,
    required this.names,
    this.datasetIndex,
  });

  /// Stable machine id, written into every saved record. Never translated,
  /// never shown to the farmer.
  final String id;

  /// Latin binomial - the one unambiguous handle across all five languages.
  final String scientificName;

  /// languageCode -> common name.
  ///
  /// Several of the Marathi entries (Kena, Lavhala, Harali, Gajar gavat,
  /// Moti/Choti dudhi, Punarnava) are the names the dataset's own authors
  /// used, which are the names Maharashtra farmers actually say. Those are
  /// the ones to trust; the rest still need a native speaker. The Kannada
  /// names are a first pass by the same standard - only Jekku, Garike,
  /// Congress kale, Shankhapushpa and Brahmadandi are solidly attested; the
  /// others are descriptive and need a Karnataka agronomist to correct them.
  final Map<String, String> names;

  /// Class index in MH-Weed16, or null for the sentinels, which the model
  /// never predicts.
  final int? datasetIndex;

  String displayName(String languageCode) =>
      names[languageCode] ?? names['en'] ?? scientificName;

  /// Chosen when the farmer says "other / I don't know". Keeping these photos
  /// is the whole point of crowd-sourced data, so an unknown label is a
  /// first-class answer, not a dead end.
  static const String unknownId = 'unknown';

  /// Chosen when the photo is of the crop, not a weed. Negative examples
  /// matter as much as positive ones.
  static const String cropId = 'crop';

  /// Indices 0-15 in MH-Weed16 order, then the two sentinels.
  static const List<WeedSpecies> all = <WeedSpecies>[
    WeedSpecies(
      datasetIndex: 0,
      id: 'commelina_benghalensis',
      scientificName: 'Commelina benghalensis',
      names: <String, String>{
        'en': 'Tropical spiderwort',
        'hi': 'कनकौआ',
        'mr': 'केना',
        'te': 'నీటి కాడ',
        'kn': 'ಕಣೆ ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 1,
      id: 'cyperus_rotundus',
      scientificName: 'Cyperus rotundus',
      names: <String, String>{
        'en': 'Purple nutsedge',
        'hi': 'मोथा',
        'mr': 'लव्हाळा',
        'te': 'తుంగ',
        'kn': 'ಜೇಕು ಹುಲ್ಲು',
      },
    ),
    WeedSpecies(
      datasetIndex: 2,
      id: 'chenopodium_album',
      scientificName: 'Chenopodium album',
      names: <String, String>{
        'en': 'Lambsquarters',
        'hi': 'बथुआ',
        'mr': 'चाकवत',
        'te': 'పప్పుకూర',
        'kn': 'ಕಾಡು ಪಾಲಕ್',
      },
    ),
    WeedSpecies(
      datasetIndex: 3,
      id: 'malva_parviflora',
      scientificName: 'Malva parviflora',
      names: <String, String>{
        'en': 'Little mallow',
        'hi': 'छोटी खतमी',
        'mr': 'लहान भेंडी तण',
        'te': 'చిన్న బెండ కలుపు',
        'kn': 'ಸಣ್ಣ ಬೆಂಡೆ ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 4,
      // The dataset prints "Euphorbia geneculata"; the accepted spelling is
      // geniculata, widely treated as a synonym of Euphorbia heterophylla.
      id: 'euphorbia_geniculata',
      scientificName: 'Euphorbia geniculata',
      names: <String, String>{
        'en': 'Wild poinsettia',
        'hi': 'बड़ी दूधी',
        'mr': 'मोठी दुधी',
        'te': 'పెద్ద నానుబాలు',
        'kn': 'ದೊಡ್ಡ ಹಾಲು ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 5,
      id: 'ipomoea_obscura',
      scientificName: 'Ipomoea obscura',
      names: <String, String>{
        'en': 'Obscure morning glory',
        'hi': 'छोटी बेल',
        'mr': 'तिरडा वेल',
        'te': 'చిన్న తీగ',
        'kn': 'ಸಣ್ಣ ಬಳ್ಳಿ ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 6,
      id: 'clitoria_ternatea',
      scientificName: 'Clitoria ternatea',
      names: <String, String>{
        'en': 'Asian pigeonwings',
        'hi': 'अपराजिता',
        'mr': 'गोकर्ण',
        'te': 'శంఖు పుష్పం',
        'kn': 'ಶಂಖಪುಷ್ಪ',
      },
    ),
    WeedSpecies(
      datasetIndex: 7,
      id: 'argemone_mexicana',
      scientificName: 'Argemone mexicana',
      names: <String, String>{
        'en': 'Mexican prickly poppy',
        'hi': 'सत्यानाशी',
        'mr': 'पिवळा धोत्रा',
        'te': 'బ్రహ్మదండి',
        'kn': 'ಬ್ರಹ್ಮದಂಡಿ',
      },
    ),
    WeedSpecies(
      datasetIndex: 8,
      id: 'euphorbia_hirta',
      scientificName: 'Euphorbia hirta',
      names: <String, String>{
        'en': 'Asthma weed',
        'hi': 'छोटी दूधी',
        'mr': 'छोटी दुधी',
        'te': 'నానుబాలు',
        'kn': 'ಸಣ್ಣ ಹಾಲು ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 9,
      id: 'digitaria_sanguinalis',
      scientificName: 'Digitaria sanguinalis',
      names: <String, String>{
        'en': 'Crabgrass',
        'hi': 'तकड़ी घास',
        'mr': 'हराळी गवत',
        'te': 'చిరు గడ్డి',
        'kn': 'ಏಡಿ ಹುಲ್ಲು',
      },
    ),
    WeedSpecies(
      datasetIndex: 10,
      id: 'parthenium_hysterophorus',
      scientificName: 'Parthenium hysterophorus',
      names: <String, String>{
        'en': 'Congress grass',
        'hi': 'गाजर घास',
        'mr': 'गाजर गवत',
        'te': 'వయ్యారి భామ',
        'kn': 'ಕಾಂಗ್ರೆಸ್ ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 11,
      id: 'euphorbia_hypericifolia',
      scientificName: 'Euphorbia hypericifolia',
      names: <String, String>{
        'en': 'Graceful sandmat',
        'hi': 'दूधी घास',
        'mr': 'नाजूक दुधी',
        'te': 'సన్నని నానుబాలు',
        'kn': 'ನಾಜೂಕು ಹಾಲು ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 12,
      id: 'senna_obtusifolia',
      scientificName: 'Senna obtusifolia',
      names: <String, String>{
        'en': 'Sicklepod',
        'hi': 'चकवड़',
        'mr': 'टाकळा',
        'te': 'తంటెము',
        'kn': 'ತಗಚೆ ಕಳೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 13,
      id: 'cynodon_dactylon',
      scientificName: 'Cynodon dactylon',
      names: <String, String>{
        'en': 'Bermuda grass',
        'hi': 'दूब घास',
        'mr': 'हरळी',
        'te': 'గరిక',
        'kn': 'ಗರಿಕೆ ಹುಲ್ಲು',
      },
    ),
    WeedSpecies(
      datasetIndex: 14,
      id: 'chamaecrista_pumila',
      scientificName: 'Chamaecrista pumila',
      names: <String, String>{
        'en': 'Dwarf cassia',
        'hi': 'छोटी चकवड़',
        'mr': 'लहान टाकळा',
        'te': 'చిన్న తంగేడు',
        'kn': 'ಸಣ್ಣ ತಗಚೆ',
      },
    ),
    WeedSpecies(
      datasetIndex: 15,
      id: 'boerhavia_diffusa',
      scientificName: 'Boerhavia diffusa',
      names: <String, String>{
        'en': 'Spreading hogweed',
        'hi': 'पुनर्नवा',
        'mr': 'पुनर्नवा',
        'te': 'పునర్నవ',
        'kn': 'ಕೊಮ್ಮೆ ಸೊಪ್ಪು',
      },
    ),

    // --- Sentinels. Never predicted by the model; only the farmer picks
    // these, so they carry no datasetIndex. ---
    WeedSpecies(
      id: cropId,
      scientificName: 'Crop plant (not a weed)',
      names: <String, String>{
        'en': 'This is my crop',
        'hi': 'यह मेरी फ़सल है',
        'mr': 'हे माझे पीक आहे',
        'te': 'ఇది నా పంట',
        'kn': 'ಇದು ನನ್ನ ಬೆಳೆ',
      },
    ),
    WeedSpecies(
      id: unknownId,
      scientificName: 'Unidentified',
      names: <String, String>{
        'en': 'Other / I do not know',
        'hi': 'कोई और / मुझे नहीं पता',
        'mr': 'दुसरे / मला माहीत नाही',
        'te': 'ఇతరం / నాకు తెలియదు',
        'kn': 'ಬೇರೆ / ನನಗೆ ಗೊತ್ತಿಲ್ಲ',
      },
    ),
  ];

  /// The 16 real species, in dataset-index order. This is the list the model
  /// predicts into; `modelClasses[i]` is class index `i`.
  static List<WeedSpecies> get modelClasses => all
      .where((WeedSpecies s) => s.datasetIndex != null)
      .toList()
    ..sort((WeedSpecies a, WeedSpecies b) =>
        a.datasetIndex!.compareTo(b.datasetIndex!));

  static Set<String> get allIds => all.map((WeedSpecies s) => s.id).toSet();

  /// Never throws: an id from an older build, or from a model trained on a
  /// different vocabulary, degrades to "unknown" rather than breaking the
  /// gallery.
  static WeedSpecies byId(String id) {
    return all.firstWhere(
      (WeedSpecies s) => s.id == id,
      orElse: () => all.last,
    );
  }

  /// Maps a raw model output index to a species. Returns the unknown
  /// sentinel for an out-of-range index instead of crashing - a mismatched
  /// model file must not take the app down in a field.
  static WeedSpecies byModelIndex(int index) {
    final List<WeedSpecies> classes = modelClasses;
    if (index < 0 || index >= classes.length) return byId(unknownId);
    return classes[index];
  }
}
