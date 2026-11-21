/// Written instructions shown under each guide video.
///
/// Separate from app_strings.dart because this is content, not interface
/// chrome: an agronomist should be able to rewrite it without reading any
/// of the UI strings, and a translator can work through one topic at a time.
///
/// NOTE FOR REVIEW: like app_strings.dart, the non-English text (Hindi,
/// Marathi, Telugu, Kannada) is a first
/// pass and needs a native speaker before a field demo. The *content* also
/// needs checking against the real hardware - the step counts and the
/// specific numbers below are placeholders written to the shape of the
/// product, and must be replaced with what the actual module requires.
library;

class GuideTopic {
  const GuideTopic({
    required this.id,
    required this.titleKey,
    required this.icon,
    required this.videoAsset,
    required this.steps,
  });

  final String id;

  /// Key into AppStrings for the topic heading.
  final String titleKey;

  /// Name of a Material icon chosen in guide_screen.dart.
  final String icon;

  /// Path the video will live at once recorded. Nothing is bundled yet, so
  /// the screen shows a placeholder card instead and says so plainly.
  final String videoAsset;

  /// languageCode -> ordered list of steps.
  final Map<String, List<String>> steps;

  List<String> stepsFor(String languageCode) =>
      steps[languageCode] ?? steps['en'] ?? const <String>[];

  static const List<GuideTopic> all = <GuideTopic>[
    GuideTopic(
      id: 'attach',
      titleKey: 'guide_attach_title',
      icon: 'backpack',
      videoAsset: 'assets/videos/attach_module.mp4',
      steps: <String, List<String>>{
        'en': <String>[
          'Put the knapsack tank down on flat ground and empty the pressure by pressing the lever once.',
          'Open the clamp on the module and slide it over the spray lance, below the handle.',
          'Tighten the clamp screw by hand until the module does not turn on the lance.',
          'Point the camera window down the lance, the same way the nozzle points.',
          'Plug the valve wire into the socket marked on the back of the module.',
        ],
        'hi': <String>[
          'छिड़काव टंकी को समतल ज़मीन पर रखें और लीवर एक बार दबाकर दबाव निकाल दें।',
          'मॉड्यूल का क्लैंप खोलें और उसे हैंडल के नीचे स्प्रे लांस पर चढ़ाएँ।',
          'क्लैंप का पेंच हाथ से तब तक कसें जब तक मॉड्यूल लांस पर घूमना बंद न कर दे।',
          'कैमरे की खिड़की को लांस की दिशा में नीचे की ओर रखें, जिस ओर नोज़ल है।',
          'वाल्व का तार मॉड्यूल के पीछे बने निशान वाले सॉकेट में लगाएँ।',
        ],
        'mr': <String>[
          'फवारणी पंप सपाट जमिनीवर ठेवा आणि लिव्हर एकदा दाबून दाब काढून टाका.',
          'मॉड्यूलचा क्लॅम्प उघडा आणि हँडलच्या खाली स्प्रे लान्सवर सरकवा.',
          'मॉड्यूल लान्सवर फिरणे थांबेपर्यंत क्लॅम्पचा स्क्रू हाताने घट्ट करा.',
          'कॅमेऱ्याची खिडकी नोझलच्या दिशेने, लान्सच्या खाली वळवा.',
          'व्हॉल्व्हची तार मॉड्यूलच्या मागे खूण असलेल्या सॉकेटमध्ये लावा.',
        ],
        'te': <String>[
          'స్ప్రే ట్యాంక్‌ను చదునైన నేలపై పెట్టి, లివర్ ఒకసారి నొక్కి ఒత్తిడిని తీసేయండి.',
          'మాడ్యూల్ క్లాంప్ తెరిచి, హ్యాండిల్ కింద స్ప్రే లాన్స్‌పై జార్చండి.',
          'మాడ్యూల్ లాన్స్‌పై తిరగడం ఆగే వరకు క్లాంప్ స్క్రూను చేతితో బిగించండి.',
          'కెమెరా కిటికీని నాజిల్ చూపే దిశలో, లాన్స్ కిందికి తిప్పండి.',
          'వాల్వ్ వైర్‌ను మాడ్యూల్ వెనుక గుర్తు ఉన్న సాకెట్‌లో పెట్టండి.',
        ],
        'kn': <String>[
          'ಸಿಂಪರಣೆ ಟ್ಯಾಂಕ್ ಅನ್ನು ಸಮತಟ್ಟಾದ ನೆಲದ ಮೇಲೆ ಇಟ್ಟು, ಲೀವರ್ ಒಮ್ಮೆ ಒತ್ತಿ ಒತ್ತಡವನ್ನು ಬಿಡಿಸಿ.',
          'ಮಾಡ್ಯೂಲ್‌ನ ಕ್ಲ್ಯಾಂಪ್ ತೆರೆದು, ಅದನ್ನು ಹ್ಯಾಂಡಲ್‌ನ ಕೆಳಗೆ ಸಿಂಪರಣೆ ಲ್ಯಾನ್ಸ್ ಮೇಲೆ ಸರಿಸಿ.',
          'ಮಾಡ್ಯೂಲ್ ಲ್ಯಾನ್ಸ್ ಮೇಲೆ ತಿರುಗದಂತೆ ಆಗುವವರೆಗೆ ಕ್ಲ್ಯಾಂಪ್ ಸ್ಕ್ರೂ ಅನ್ನು ಕೈಯಿಂದ ಬಿಗಿ ಮಾಡಿ.',
          'ಕ್ಯಾಮೆರಾ ಕಿಟಕಿಯನ್ನು ನಾಜಲ್ ತೋರಿಸುವ ದಿಕ್ಕಿನಲ್ಲೇ, ಲ್ಯಾನ್ಸ್ ಉದ್ದಕ್ಕೆ ಕೆಳಗೆ ತಿರುಗಿಸಿ.',
          'ವಾಲ್ವ್ ತಂತಿಯನ್ನು ಮಾಡ್ಯೂಲ್‌ನ ಹಿಂಭಾಗದಲ್ಲಿ ಗುರುತಿಸಿದ ಸಾಕೆಟ್‌ಗೆ ಜೋಡಿಸಿ.',
        ],
      },
    ),
    GuideTopic(
      id: 'clean_nozzle',
      titleKey: 'guide_clean_title',
      icon: 'water_drop',
      videoAsset: 'assets/videos/clean_nozzle.mp4',
      steps: <String, List<String>>{
        'en': <String>[
          'Release all pressure from the tank before touching the nozzle.',
          'Unscrew the nozzle cap by hand. Keep the small rubber ring safe - a lost ring causes drips.',
          'Rinse the nozzle tip in clean water. Never use a pin or wire; it widens the hole and ruins the spray.',
          'Use an old toothbrush on the mesh filter if it looks blocked.',
          'Refit the ring, screw the cap back on, and test with clean water before adding chemical.',
        ],
        'hi': <String>[
          'नोज़ल छूने से पहले टंकी का पूरा दबाव निकाल दें।',
          'नोज़ल की टोपी हाथ से खोलें। छोटा रबर का छल्ला सँभालकर रखें - छल्ला खोने पर टपकन होती है।',
          'नोज़ल की नोक साफ़ पानी में धोएँ। पिन या तार कभी न डालें; इससे छेद बड़ा हो जाता है और छिड़काव बिगड़ जाता है।',
          'जाली वाला फ़िल्टर जाम लगे तो पुराने टूथब्रश से साफ़ करें।',
          'छल्ला वापस लगाएँ, टोपी कसें, और दवा डालने से पहले साफ़ पानी से जाँच लें।',
        ],
        'mr': <String>[
          'नोझलला हात लावण्यापूर्वी टाकीतील संपूर्ण दाब काढून टाका.',
          'नोझलची टोपी हाताने उघडा. लहान रबरी रिंग जपून ठेवा - रिंग हरवली तर गळती होते.',
          'नोझलचे टोक स्वच्छ पाण्यात धुवा. पिन किंवा तार कधीही घालू नका; छिद्र मोठे होऊन फवारणी बिघडते.',
          'जाळीचा फिल्टर तुंबला असेल तर जुन्या ब्रशने साफ करा.',
          'रिंग परत बसवा, टोपी घट्ट करा आणि औषध टाकण्याआधी स्वच्छ पाण्याने तपासा.',
        ],
        'te': <String>[
          'నాజిల్‌ను ముట్టుకునే ముందు ట్యాంక్‌లోని ఒత్తిడిని పూర్తిగా తీసేయండి.',
          'నాజిల్ మూతను చేతితో తీయండి. చిన్న రబ్బరు రింగ్‌ను జాగ్రత్తగా ఉంచండి - రింగ్ పోతే కారుతుంది.',
          'నాజిల్ కొనను శుభ్రమైన నీటిలో కడగండి. పిన్ లేదా వైర్ ఎప్పుడూ పెట్టవద్దు; రంధ్రం పెద్దదై స్ప్రే పాడవుతుంది.',
          'వలయ ఫిల్టర్ మూసుకుపోతే పాత బ్రష్‌తో శుభ్రం చేయండి.',
          'రింగ్ తిరిగి పెట్టి, మూత బిగించి, మందు వేసే ముందు శుభ్రమైన నీటితో పరీక్షించండి.',
        ],
        'kn': <String>[
          'ನಾಜಲ್ ಮುಟ್ಟುವ ಮೊದಲು ಟ್ಯಾಂಕ್‌ನ ಪೂರ್ತಿ ಒತ್ತಡವನ್ನು ಬಿಡಿಸಿ.',
          'ನಾಜಲ್ ಮುಚ್ಚಳವನ್ನು ಕೈಯಿಂದ ತಿರುಗಿಸಿ ತೆಗೆಯಿರಿ. ಸಣ್ಣ ರಬ್ಬರ್ ಉಂಗುರವನ್ನು ಜೋಪಾನವಾಗಿ ಇಡಿ - ಉಂಗುರ ಕಳೆದರೆ ಹನಿ ಸೋರುತ್ತದೆ.',
          'ನಾಜಲ್ ತುದಿಯನ್ನು ಶುದ್ಧ ನೀರಿನಲ್ಲಿ ತೊಳೆಯಿರಿ. ಪಿನ್ ಅಥವಾ ತಂತಿ ಎಂದಿಗೂ ಬಳಸಬೇಡಿ; ಅದು ರಂಧ್ರವನ್ನು ಅಗಲ ಮಾಡಿ ಸಿಂಪರಣೆಯನ್ನು ಹಾಳು ಮಾಡುತ್ತದೆ.',
          'ಜಾಲರಿ ಫಿಲ್ಟರ್ ಕಟ್ಟಿಕೊಂಡಂತೆ ಕಾಣಿಸಿದರೆ ಹಳೆಯ ಹಲ್ಲುಜ್ಜುವ ಬ್ರಷ್ ಬಳಸಿ.',
          'ಉಂಗುರವನ್ನು ಮತ್ತೆ ಜೋಡಿಸಿ, ಮುಚ್ಚಳ ಬಿಗಿ ಮಾಡಿ, ಔಷಧ ಹಾಕುವ ಮೊದಲು ಶುದ್ಧ ನೀರಿನಿಂದ ಪರೀಕ್ಷಿಸಿ.',
        ],
      },
    ),
    GuideTopic(
      id: 'change_valve',
      titleKey: 'guide_valve_title',
      icon: 'tune',
      videoAsset: 'assets/videos/change_valve.mp4',
      steps: <String, List<String>>{
        'en': <String>[
          'Switch the module off and unplug the valve wire first.',
          'Release the tank pressure and let any liquid in the line drain into the tank.',
          'Hold the fitting below the valve with one spanner and loosen the valve with the other. Turning only one way will twist the lance.',
          'Fit the new valve with the arrow pointing the way the liquid flows, towards the nozzle.',
          'Tighten by hand plus a quarter turn, plug the wire back in, and test with clean water for leaks.',
        ],
        'hi': <String>[
          'पहले मॉड्यूल बंद करें और वाल्व का तार निकाल दें।',
          'टंकी का दबाव निकालें और पाइप में बचा तरल टंकी में गिरने दें।',
          'वाल्व के नीचे वाली फ़िटिंग को एक पाने से पकड़ें और दूसरे पाने से वाल्व ढीला करें। सिर्फ़ एक ओर घुमाने से लांस मुड़ जाएगा।',
          'नया वाल्व इस तरह लगाएँ कि तीर का निशान बहाव की दिशा में, नोज़ल की ओर हो।',
          'हाथ से कसकर चौथाई घुमाव और दें, तार वापस लगाएँ, और साफ़ पानी से रिसाव जाँचें।',
        ],
        'mr': <String>[
          'आधी मॉड्यूल बंद करा आणि व्हॉल्व्हची तार काढा.',
          'टाकीतील दाब काढा आणि पाइपमधील उरलेले द्रव टाकीत पडू द्या.',
          'व्हॉल्व्हखालची फिटिंग एका पान्याने धरा आणि दुसऱ्या पान्याने व्हॉल्व्ह सैल करा. एकाच बाजूने फिरवल्यास लान्स वाकेल.',
          'नवा व्हॉल्व्ह बाणाची खूण प्रवाहाच्या दिशेने, नोझलकडे येईल असा बसवा.',
          'हाताने घट्ट करून आणखी पाव वळण द्या, तार परत लावा आणि स्वच्छ पाण्याने गळती तपासा.',
        ],
        'te': <String>[
          'ముందు మాడ్యూల్ ఆఫ్ చేసి వాల్వ్ వైర్ తీసేయండి.',
          'ట్యాంక్ ఒత్తిడిని తీసేసి, పైపులో మిగిలిన ద్రవం ట్యాంక్‌లోకి పడనివ్వండి.',
          'వాల్వ్ కింది ఫిట్టింగ్‌ను ఒక స్పానర్‌తో పట్టుకుని, రెండో స్పానర్‌తో వాల్వ్ వదులు చేయండి. ఒకవైపే తిప్పితే లాన్స్ వంగిపోతుంది.',
          'కొత్త వాల్వ్‌ను బాణం గుర్తు ప్రవాహ దిశలో, నాజిల్ వైపు ఉండేలా బిగించండి.',
          'చేతితో బిగించి మరో పావు తిప్పు ఇచ్చి, వైర్ తిరిగి పెట్టి, శుభ్రమైన నీటితో లీక్ పరీక్షించండి.',
        ],
        'kn': <String>[
          'ಮೊದಲು ಮಾಡ್ಯೂಲ್ ಅನ್ನು ಆಫ್ ಮಾಡಿ ಮತ್ತು ವಾಲ್ವ್ ತಂತಿಯನ್ನು ಕಳಚಿ.',
          'ಟ್ಯಾಂಕ್ ಒತ್ತಡ ಬಿಡಿಸಿ, ಪೈಪಿನಲ್ಲಿ ಉಳಿದ ದ್ರವ ಟ್ಯಾಂಕ್‌ಗೆ ಹರಿದು ಹೋಗಲು ಬಿಡಿ.',
          'ವಾಲ್ವ್‌ನ ಕೆಳಗಿನ ಫಿಟ್ಟಿಂಗ್ ಅನ್ನು ಒಂದು ಸ್ಪ್ಯಾನರ್‌ನಿಂದ ಹಿಡಿದು, ಇನ್ನೊಂದರಿಂದ ವಾಲ್ವ್ ಸಡಿಲ ಮಾಡಿ. ಒಂದೇ ಕಡೆ ತಿರುಗಿಸಿದರೆ ಲ್ಯಾನ್ಸ್ ತಿರುಚಿಕೊಳ್ಳುತ್ತದೆ.',
          'ಹೊಸ ವಾಲ್ವ್ ಅನ್ನು, ಅದರ ಬಾಣ ದ್ರವ ಹರಿಯುವ ದಿಕ್ಕಿಗೆ ಅಂದರೆ ನಾಜಲ್ ಕಡೆಗೆ ತೋರಿಸುವಂತೆ ಜೋಡಿಸಿ.',
          'ಕೈಯಿಂದ ಬಿಗಿ ಮಾಡಿ ಇನ್ನೂ ಕಾಲು ತಿರುವು ಕೊಡಿ, ತಂತಿಯನ್ನು ಮತ್ತೆ ಜೋಡಿಸಿ, ಸೋರಿಕೆಗಾಗಿ ಶುದ್ಧ ನೀರಿನಿಂದ ಪರೀಕ್ಷಿಸಿ.',
        ],
      },
    ),
    GuideTopic(
      id: 'battery',
      titleKey: 'guide_battery_title',
      icon: 'battery_charging_full',
      videoAsset: 'assets/videos/battery.mp4',
      steps: <String, List<String>>{
        'en': <String>[
          'Charge fully the night before spraying. A part-charged pack will stop in the middle of a field.',
          'Charge indoors, away from the tank and away from any chemical.',
          'A steady green light means charged. A blinking light means the pack is still filling.',
          'If the pack gets hot or swells, stop using it and do not charge it again.',
        ],
        'hi': <String>[
          'छिड़काव से एक रात पहले पूरी चार्जिंग कर लें। आधी चार्ज बैटरी खेत के बीच में बंद हो जाएगी।',
          'चार्जिंग घर के अंदर करें, टंकी और दवा से दूर।',
          'लगातार हरी बत्ती का मतलब पूरा चार्ज। टिमटिमाती बत्ती का मतलब अभी चार्ज हो रही है।',
          'बैटरी गरम हो या फूल जाए तो उसका इस्तेमाल बंद कर दें और दोबारा चार्ज न करें।',
        ],
        'mr': <String>[
          'फवारणीच्या आदल्या रात्री पूर्ण चार्ज करा. अर्धवट चार्ज बॅटरी शेताच्या मध्येच बंद पडेल.',
          'चार्जिंग घरात करा, टाकी आणि औषधापासून दूर.',
          'सतत हिरवा दिवा म्हणजे पूर्ण चार्ज. लुकलुकणारा दिवा म्हणजे अजून चार्ज होत आहे.',
          'बॅटरी गरम झाली किंवा फुगली तर वापरणे थांबवा आणि पुन्हा चार्ज करू नका.',
        ],
        'te': <String>[
          'స్ప్రే చేసే ముందు రాత్రే పూర్తిగా ఛార్జ్ చేయండి. సగం ఛార్జ్ బ్యాటరీ పొలం మధ్యలో ఆగిపోతుంది.',
          'ఛార్జింగ్ ఇంట్లో చేయండి, ట్యాంక్ మరియు మందుకు దూరంగా.',
          'స్థిరమైన ఆకుపచ్చ దీపం అంటే పూర్తి ఛార్జ్. మిణుకుమనే దీపం అంటే ఇంకా ఛార్జ్ అవుతోంది.',
          'బ్యాటరీ వేడెక్కినా, ఉబ్బినా వాడటం ఆపేయండి, మళ్ళీ ఛార్జ్ చేయవద్దు.',
        ],
        'kn': <String>[
          'ಸಿಂಪರಣೆಯ ಹಿಂದಿನ ರಾತ್ರಿ ಪೂರ್ತಿ ಚಾರ್ಜ್ ಮಾಡಿ. ಅರ್ಧ ಚಾರ್ಜ್ ಇರುವ ಬ್ಯಾಟರಿ ಹೊಲದ ಮಧ್ಯದಲ್ಲೇ ನಿಂತು ಹೋಗುತ್ತದೆ.',
          'ಮನೆಯ ಒಳಗೆ, ಟ್ಯಾಂಕ್ ಮತ್ತು ಯಾವುದೇ ಔಷಧದಿಂದ ದೂರ ಇಟ್ಟು ಚಾರ್ಜ್ ಮಾಡಿ.',
          'ಸ್ಥಿರವಾದ ಹಸಿರು ದೀಪ ಎಂದರೆ ಚಾರ್ಜ್ ಆಗಿದೆ. ಮಿಣುಕುವ ದೀಪ ಎಂದರೆ ಇನ್ನೂ ಚಾರ್ಜ್ ಆಗುತ್ತಿದೆ.',
          'ಬ್ಯಾಟರಿ ಬಿಸಿಯಾದರೆ ಅಥವಾ ಊದಿಕೊಂಡರೆ, ಬಳಕೆ ನಿಲ್ಲಿಸಿ ಮತ್ತು ಮತ್ತೆ ಚಾರ್ಜ್ ಮಾಡಬೇಡಿ.',
        ],
      },
    ),
    GuideTopic(
      id: 'safety',
      titleKey: 'guide_safety_title',
      icon: 'health_and_safety',
      videoAsset: 'assets/videos/safety.mp4',
      steps: <String, List<String>>{
        'en': <String>[
          'Wear a mask, gloves and full sleeves. Cover your eyes.',
          'Spray with the wind behind you, never into your own face.',
          'Do not spray in strong wind or in the hottest part of the day.',
          'Do not eat, drink or smoke while spraying. Wash hands and face before you do.',
          'Keep children and animals out of the field until the spray has dried.',
          'If you feel dizzy or sick, stop at once, get into fresh air, and see a doctor. Carry the chemical label with you.',
        ],
        'hi': <String>[
          'मास्क, दस्ताने और पूरी बाँह के कपड़े पहनें। आँखें ढकें।',
          'हवा पीठ की ओर रखकर छिड़काव करें, कभी अपने मुँह की ओर नहीं।',
          'तेज़ हवा में या दिन की सबसे गर्म घड़ी में छिड़काव न करें।',
          'छिड़काव के दौरान कुछ खाएँ, पिएँ या धूम्रपान न करें। पहले हाथ-मुँह धोएँ।',
          'छिड़काव सूखने तक बच्चों और जानवरों को खेत से दूर रखें।',
          'चक्कर आए या तबीयत बिगड़े तो तुरंत रोकें, खुली हवा में जाएँ और डॉक्टर को दिखाएँ। दवा का लेबल साथ ले जाएँ।',
        ],
        'mr': <String>[
          'मास्क, हातमोजे आणि पूर्ण बाह्यांचे कपडे घाला. डोळे झाका.',
          'वारा पाठीमागे ठेवून फवारणी करा, कधीही स्वतःच्या तोंडाकडे नको.',
          'जोरदार वाऱ्यात किंवा दिवसाच्या सर्वात उष्ण वेळी फवारणी करू नका.',
          'फवारणी करताना खाऊ, पिऊ किंवा धूम्रपान करू नका. आधी हात-तोंड धुवा.',
          'फवारणी वाळेपर्यंत मुले आणि जनावरे शेतापासून दूर ठेवा.',
          'चक्कर आली किंवा बरे वाटत नसेल तर लगेच थांबा, मोकळ्या हवेत जा आणि डॉक्टरांना दाखवा. औषधाचे लेबल सोबत न्या.',
        ],
        'te': <String>[
          'మాస్క్, గ్లౌజులు, పూర్తి చేతుల దుస్తులు ధరించండి. కళ్ళు కప్పుకోండి.',
          'గాలి వీపు వైపు ఉంచి స్ప్రే చేయండి, ఎప్పుడూ మీ ముఖం వైపు కాదు.',
          'బలమైన గాలిలో లేదా రోజులో అత్యంత వేడి సమయంలో స్ప్రే చేయవద్దు.',
          'స్ప్రే చేస్తూ తినవద్దు, తాగవద్దు, పొగ తాగవద్దు. ముందు చేతులు, ముఖం కడుక్కోండి.',
          'స్ప్రే ఆరే వరకు పిల్లలను, జంతువులను పొలం నుండి దూరంగా ఉంచండి.',
          'తల తిరిగినా, ఒంట్లో బాగులేకపోయినా వెంటనే ఆపి, మంచి గాలిలోకి వెళ్ళి, డాక్టర్‌ను కలవండి. మందు లేబుల్ వెంట తీసుకెళ్ళండి.',
        ],
        'kn': <String>[
          'ಮಾಸ್ಕ್, ಕೈಗವಸು ಮತ್ತು ಪೂರ್ಣ ತೋಳಿನ ಬಟ್ಟೆ ಹಾಕಿ. ಕಣ್ಣುಗಳನ್ನು ಮುಚ್ಚಿಕೊಳ್ಳಿ.',
          'ಗಾಳಿ ಬೆನ್ನ ಹಿಂದಿನಿಂದ ಬರುವಂತೆ ಸಿಂಪರಣೆ ಮಾಡಿ, ಎಂದಿಗೂ ನಿಮ್ಮ ಮುಖದ ಕಡೆಗೆ ಮಾಡಬೇಡಿ.',
          'ಜೋರು ಗಾಳಿಯಲ್ಲಿ ಅಥವಾ ದಿನದ ಅತಿ ಬಿಸಿಲಿನ ಹೊತ್ತಿನಲ್ಲಿ ಸಿಂಪರಣೆ ಮಾಡಬೇಡಿ.',
          'ಸಿಂಪರಣೆ ಮಾಡುವಾಗ ತಿನ್ನಬೇಡಿ, ಕುಡಿಯಬೇಡಿ, ಹೊಗೆ ಸೇದಬೇಡಿ. ಅದಕ್ಕೂ ಮೊದಲು ಕೈ ಮತ್ತು ಮುಖ ತೊಳೆದುಕೊಳ್ಳಿ.',
          'ಸಿಂಪರಣೆ ಒಣಗುವವರೆಗೆ ಮಕ್ಕಳನ್ನು ಮತ್ತು ಪ್ರಾಣಿಗಳನ್ನು ಹೊಲದಿಂದ ದೂರ ಇಡಿ.',
          'ತಲೆ ಸುತ್ತು ಬಂದರೆ ಅಥವಾ ಸರಿ ಇಲ್ಲ ಎನಿಸಿದರೆ, ಕೂಡಲೇ ನಿಲ್ಲಿಸಿ, ತೆರೆದ ಗಾಳಿಗೆ ಹೋಗಿ, ವೈದ್ಯರನ್ನು ಕಾಣಿ. ಔಷಧದ ಲೇಬಲ್ ಅನ್ನು ಜೊತೆಯಲ್ಲಿ ಒಯ್ಯಿರಿ.',
        ],
      },
    ),
  ];
}
