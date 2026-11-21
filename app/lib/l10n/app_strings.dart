/// Offline, codegen-free localisation.
///
/// Everything the farmer can see lives in this one file so a translator can
/// fix wording without touching Dart logic, and so the app never needs a
/// network call (or a generated .arb pipeline) to render in another language.
///
/// NOTE FOR REVIEW: the Hindi / Marathi / Telugu / Kannada strings below are
/// a working first pass. They must be checked by a native speaker before any
/// field demo - agricultural vocabulary especially ("nozzle", "valve",
/// "knapsack") varies a lot by region.
///
/// The weedicide (wd_*) strings are the one place where a mistranslation can
/// cost a farmer a crop. They need checking by someone who has read the
/// product label, not only by a native speaker.
library;

class AppLanguage {
  const AppLanguage({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.ttsLocale,
  });

  /// Short code used as the map key and the persisted preference.
  final String code;

  /// Name in English, for the developer-facing side of the picker.
  final String englishName;

  /// Name written in its own script - this is what the farmer taps.
  final String nativeName;

  /// BCP-47 tag handed to the text-to-speech engine.
  final String ttsLocale;

  static const List<AppLanguage> supported = <AppLanguage>[
    AppLanguage(
      code: 'en',
      englishName: 'English',
      nativeName: 'English',
      ttsLocale: 'en-IN',
    ),
    AppLanguage(
      code: 'hi',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      ttsLocale: 'hi-IN',
    ),
    AppLanguage(
      code: 'mr',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      ttsLocale: 'mr-IN',
    ),
    AppLanguage(
      code: 'te',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      ttsLocale: 'te-IN',
    ),
    AppLanguage(
      code: 'kn',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      ttsLocale: 'kn-IN',
    ),
  ];

  static AppLanguage byCode(String code) {
    return supported.firstWhere(
      (AppLanguage l) => l.code == code,
      orElse: () => supported.first,
    );
  }
}

class AppStrings {
  AppStrings._();

  /// languageCode -> key -> text.
  static const Map<String, Map<String, String>> _values =
      <String, Map<String, String>>{
    'en': <String, String>{
      'crop_cotton': 'Cotton',
      'crop_onion': 'Onion',
      'crop_chilli': 'Chilli',
      'crop_mustard': 'Mustard',
      'crop_chickpea': 'Chickpea (gram)',
      'wd_table_title': 'Weedicide for this weed, by crop',
      'wd_find_your_crop':
          'Find your crop in this list. If your crop is not here, the closest one is only a guide - check the label on the pack before you buy.',
      'wd_timing_pendimethalin':
          'Pre-emergence, within 2 days of sowing, on moist soil and before the weeds come up. It does not kill weeds that are already standing.',
      'wd_timing_pendimethalin_transplant':
          'Pre-emergence, within 0 to 4 days of transplanting, before the weeds come up. It does not kill weeds that are already standing.',
      'crop_maize': 'Maize',
      'crop_sugarcane': 'Sugarcane',
      'crop_potato': 'Potato',
      'wd_timing_maize':
          'Pre-emergence, within 2 to 3 days of sowing, on moist soil. Or early post-emergence up to 20 days after sowing, when the weeds have 2 to 3 leaves.',
      'wd_timing_sugarcane':
          'Pre-emergence, within 3 days of planting, on moist soil.',
      'wd_timing_potato':
          'Pre-emergence, 3 to 4 days after planting, before the crop comes up.',
      'wd_note_atrazine':
          'The soil must be moist. Do not use on sandy soil or on soil with little organic matter - the crop itself can be damaged. Use the lower dose on light soil.',
      'care_callee': 'Ek Boond Support',
      'care_calling': 'Calling...',
      'care_ringing': 'Ringing...',
      'care_end_call': 'End call',
      // --- Customer care ---
      'tile_care': 'Customer Care',
      'care_title': 'Customer Care',
      'care_intro':
          'Something not working, or not clear? Talk to the Ek Boond team.',
      'care_call': 'Call us',
      'care_whatsapp': 'Message on WhatsApp',
      'care_email': 'Email us',
      'care_hours': 'Phone: 9 am to 7 pm, Monday to Saturday',
      'care_copied': 'Copied',
      'care_copy_hint': 'Press and hold to copy',
      'care_no_dialer':
          'This phone cannot place calls. Our number is written above.',
      'care_no_email': 'No email app was found. Our address is written above.',
      'care_no_whatsapp': 'WhatsApp was not found on this phone.',
      'care_network_note':
          'Calling and email need your phone network. Everything else in this app works without internet.',
      // --- Weedicide advice ---
      'wd_title': 'If this is correct, spray this',
      'wd_for_crop': 'For your crop',
      'wd_product': 'Weedicide',
      'wd_sold_as': 'Sold as',
      'wd_dose_acre': 'Dose per acre',
      'wd_dose_litre': 'Per litre of water',
      'wd_dose_tank': 'In one 15 litre tank',
      'wd_water': 'Water per acre',
      'wd_when': 'When to spray',
      'wd_safety_title': 'Before you spray',
      'wd_safety_ppe':
          'Wear a mask, gloves and full sleeves, and cover your eyes.',
      'wd_safety_wind':
          'Do not spray in strong wind, in the hottest part of the day, or if rain is likely within six hours.',
      'wd_safety_label':
          'Read the label on the pack. The label is the final word, not this app.',
      'wd_safety_confirm':
          'Confirm the product and the dose with your dealer or your local KVK before you buy.',
      'wd_no_crop':
          'Set your crop to get one clear answer. The right weedicide depends on what you have sown, and the wrong one can kill your crop - so until then, every crop is listed below.',
      'wd_set_crop': 'Set my crop',
      'wd_unknown_crop':
          'Your crop is not in our list yet. Below is the weedicide for every crop we have checked - find the one closest to yours.',
      'wd_none_for_weed': 'We do not have a checked weedicide for this weed yet.',
      'wd_mix_metsulfuron':
          'This amount is too small to weigh out for one tank. Dissolve the whole 8 g packet in 1 litre of water, then add 75 ml of that mix to each 15 litre tank.',
      'wd_timing_soybean':
          'Early post-emergence, 15 to 20 days after sowing, when the weeds have 2 to 4 leaves.',
      'wd_timing_groundnut':
          'Early post-emergence, 15 to 20 days after sowing, when the weeds have 2 to 4 leaves.',
      'wd_timing_pulses':
          'Early post-emergence, 15 to 20 days after sowing, when the weeds have 2 to 4 leaves.',
      'wd_timing_wheat':
          '25 to 35 days after sowing, when the weeds have 3 to 4 leaves, after the first irrigation.',
      'crop_soybean': 'Soybean',
      'crop_groundnut': 'Groundnut',
      'crop_pulses': 'Urad, moong or arhar',
      'crop_wheat': 'Wheat',
      'app_name': 'EK BOOND',
      'tile_language': 'Language',
      'tile_info': 'Guide',
      'tile_offline': 'Offline',
      'tile_scan': 'Scan & Upload',
      'tile_more': 'More',
      'home_subtitle': 'Tap a button to begin',
      'crop_status_none': 'No crop set - tap to add',
      'crop_sown': 'sown',
      'crop_day': 'day',
      'language_title': 'Choose language',
      'language_hint': 'The whole app changes to this language.',
      'language_readaloud': 'Read aloud',
      'language_readaloud_hint':
          'When this is on, every screen can be read out to you. Tap the speaker on any screen.',
      'language_saved': 'Language saved',
      'guide_title': 'Guide',
      'guide_intro':
          'Short videos and steps for using the Ek Boond sprayer module.',
      'guide_video_placeholder': 'Video coming soon',
      'guide_video_placeholder_body':
          'The video for this step has not been added yet. The written steps below cover the same thing.',
      'guide_steps': 'Steps',
      'guide_attach_title': 'Attach the module to a knapsack',
      'guide_clean_title': 'Clean the nozzle',
      'guide_valve_title': 'Change the valve',
      'guide_battery_title': 'Charge and check the battery',
      'guide_safety_title': 'Safety while spraying',
      'offline_title': 'Offline',
      'offline_explain':
          'This app works fully without internet. Your photos are kept on this phone.',
      'offline_stored': 'Photos kept on this phone',
      'offline_pending': 'Waiting to be shared',
      'offline_storage_used': 'Space used',
      'offline_no_upload_yet':
          'Sharing to the Ek Boond server is not switched on yet. Nothing leaves this phone.',
      'offline_open_gallery': 'See my photos',
      'scan_title': 'Scan & Upload',
      'scan_instruction':
          'Hold the phone about one arm above the plant, pointing straight down. Keep the plant in the middle, with some soil showing around it.',
      'scan_capture': 'Take photo',
      'scan_pick': 'Choose a saved photo',
      'scan_retake': 'Take again',
      'scan_analysing': 'Looking at the photo...',
      'scan_result_title': 'What we think this is',
      'scan_confidence': 'Confidence',
      'scan_is_this_right': 'Is this correct?',
      'scan_yes_correct': 'Yes, correct',
      'scan_no_wrong': 'No, let me fix it',
      'scan_pick_label': 'Choose the correct name',
      'scan_other_label': 'Other / I do not know',
      'scan_save': 'Save photo',
      'scan_saved': 'Saved on this phone',
      'scan_no_camera': 'No camera found on this phone.',
      'scan_permission_denied':
          'The app needs permission to use the camera. Open Settings and allow Camera.',
      'scan_model_missing':
          'No trained model is installed yet, so this name is only a placeholder. Your photo is still saved and is still useful.',
      'gallery_title': 'My photos',
      'gallery_empty': 'No photos yet. Use Scan & Upload to add one.',
      'gallery_delete': 'Delete',
      'gallery_delete_confirm': 'Delete this photo?',
      'gallery_label': 'Name',
      'gallery_taken': 'Taken',
      'more_title': 'More',
      'more_crop': 'My crop',
      'more_about': 'About Ek Boond',
      'more_storage': 'Storage',
      'more_reset': 'Reset app',
      'more_reset_confirm':
          'This deletes every photo and setting on this phone. This cannot be undone.',
      'crop_title': 'My crop',
      'crop_name': 'Crop name',
      'crop_sowing_date': 'Sowing date',
      'crop_pick_date': 'Choose date',
      'crop_save': 'Save',
      'common_cancel': 'Cancel',
      'common_delete': 'Delete',
      'common_ok': 'OK',
      'common_back': 'Back',
      'common_saved': 'Saved',
      'common_speak': 'Read this page aloud',
      'common_stop': 'Stop',
    },
    'hi': <String, String>{
      'crop_cotton': 'कपास',
      'crop_onion': 'प्याज़',
      'crop_chilli': 'मिर्च',
      'crop_mustard': 'सरसों',
      'crop_chickpea': 'चना',
      'wd_table_title': 'इस खरपतवार की दवा, फ़सल के अनुसार',
      'wd_find_your_crop':
          'इस सूची में अपनी फ़सल ढूँढें। अगर आपकी फ़सल यहाँ नहीं है, तो सबसे मिलती-जुलती फ़सल सिर्फ़ एक संकेत है - ख़रीदने से पहले डिब्बे का लेबल पढ़ें।',
      'wd_timing_pendimethalin':
          'अंकुरण से पहले, बुवाई के 2 दिन के भीतर, नम मिट्टी पर और खरपतवार निकलने से पहले। पहले से खड़े खरपतवार इससे नहीं मरते।',
      'wd_timing_pendimethalin_transplant':
          'अंकुरण से पहले, रोपाई के 0 से 4 दिन के भीतर, खरपतवार निकलने से पहले। पहले से खड़े खरपतवार इससे नहीं मरते।',
      'crop_maize': 'मक्का',
      'crop_sugarcane': 'गन्ना',
      'crop_potato': 'आलू',
      'wd_timing_maize':
          'अंकुरण से पहले, बुवाई के 2 से 3 दिन के भीतर, नम मिट्टी पर। या अंकुरण के बाद जल्दी, बुवाई के 20 दिन तक, जब खरपतवार में 2 से 3 पत्ते हों।',
      'wd_timing_sugarcane':
          'अंकुरण से पहले, रोपाई के 3 दिन के भीतर, नम मिट्टी पर।',
      'wd_timing_potato':
          'अंकुरण से पहले, रोपाई के 3 से 4 दिन बाद, फ़सल निकलने से पहले।',
      'wd_note_atrazine':
          'मिट्टी नम होनी चाहिए। रेतीली मिट्टी या कम जैविक पदार्थ वाली मिट्टी में इस्तेमाल न करें - फ़सल को ही नुक़सान हो सकता है। हल्की मिट्टी में कम मात्रा लें।',
      'care_callee': 'एक बूँद सहायता',
      'care_calling': 'कॉल हो रही है...',
      'care_ringing': 'घंटी बज रही है...',
      'care_end_call': 'कॉल ख़त्म करें',
      // --- Customer care ---
      'tile_care': 'सहायता',
      'care_title': 'ग्राहक सहायता',
      'care_intro':
          'कुछ काम नहीं कर रहा, या समझ नहीं आ रहा? एक बूँद टीम से बात करें।',
      'care_call': 'हमें फ़ोन करें',
      'care_whatsapp': 'व्हाट्सएप पर संदेश भेजें',
      'care_email': 'हमें ईमेल करें',
      'care_hours': 'फ़ोन: सुबह 9 से शाम 7 बजे, सोमवार से शनिवार',
      'care_copied': 'कॉपी हो गया',
      'care_copy_hint': 'कॉपी करने के लिए दबाकर रखें',
      'care_no_dialer': 'यह फ़ोन कॉल नहीं कर सकता। हमारा नंबर ऊपर लिखा है।',
      'care_no_email': 'कोई ईमेल ऐप नहीं मिला। हमारा पता ऊपर लिखा है।',
      'care_no_whatsapp': 'इस फ़ोन में व्हाट्सएप नहीं मिला।',
      'care_network_note':
          'फ़ोन और ईमेल के लिए नेटवर्क चाहिए। ऐप का बाकी सब बिना इंटरनेट चलता है।',
      // --- Weedicide advice ---
      'wd_title': 'यह सही है तो यह छिड़कें',
      'wd_for_crop': 'आपकी फ़सल के लिए',
      'wd_product': 'खरपतवार नाशक',
      'wd_sold_as': 'बाज़ार में नाम',
      'wd_dose_acre': 'प्रति एकड़ मात्रा',
      'wd_dose_litre': 'प्रति लीटर पानी',
      'wd_dose_tank': 'एक 15 लीटर टंकी में',
      'wd_water': 'प्रति एकड़ पानी',
      'wd_when': 'कब छिड़कें',
      'wd_safety_title': 'छिड़कने से पहले',
      'wd_safety_ppe': 'मास्क, दस्ताने और पूरी आस्तीन पहनें, और आँखें ढकें।',
      'wd_safety_wind':
          'तेज़ हवा में, दिन की सबसे ज़्यादा गर्मी में, या छह घंटे में बारिश की सम्भावना हो तो छिड़काव न करें।',
      'wd_safety_label':
          'डिब्बे पर लिखा लेबल पढ़ें। अंतिम बात लेबल की है, इस ऐप की नहीं।',
      'wd_safety_confirm':
          'ख़रीदने से पहले दवा और मात्रा अपने दुकानदार या नज़दीकी केवीके से पक्की कर लें।',
      'wd_no_crop':
          'एक साफ़ जवाब पाने के लिए अपनी फ़सल चुनें। सही दवा इस पर निर्भर है कि आपने क्या बोया है, और ग़लत दवा फ़सल मार सकती है - तब तक नीचे हर फ़सल दी गई है।',
      'wd_set_crop': 'मेरी फ़सल चुनें',
      'wd_unknown_crop':
          'आपकी फ़सल अभी हमारी सूची में नहीं है। नीचे हर जाँची हुई फ़सल की दवा दी गई है - अपनी फ़सल से सबसे मिलती-जुलती चुनें।',
      'wd_none_for_weed':
          'इस खरपतवार के लिए हमारे पास अभी जाँची हुई दवा नहीं है।',
      'wd_mix_metsulfuron':
          'एक टंकी के लिए यह मात्रा तोलने में बहुत कम है। पूरा 8 ग्राम का पैकेट 1 लीटर पानी में घोलें, फिर उस घोल का 75 मिलीलीटर हर 15 लीटर टंकी में डालें।',
      'wd_timing_soybean':
          'अंकुरण के बाद जल्दी, बुवाई के 15 से 20 दिन बाद, जब खरपतवार में 2 से 4 पत्ते हों।',
      'wd_timing_groundnut':
          'अंकुरण के बाद जल्दी, बुवाई के 15 से 20 दिन बाद, जब खरपतवार में 2 से 4 पत्ते हों।',
      'wd_timing_pulses':
          'अंकुरण के बाद जल्दी, बुवाई के 15 से 20 दिन बाद, जब खरपतवार में 2 से 4 पत्ते हों।',
      'wd_timing_wheat':
          'बुवाई के 25 से 35 दिन बाद, जब खरपतवार में 3 से 4 पत्ते हों, पहली सिंचाई के बाद।',
      'crop_soybean': 'सोयाबीन',
      'crop_groundnut': 'मूँगफली',
      'crop_pulses': 'उड़द, मूँग या अरहर',
      'crop_wheat': 'गेहूँ',
      'app_name': 'एक बूँद',
      'tile_language': 'भाषा',
      'tile_info': 'मार्गदर्शन',
      'tile_offline': 'बिना इंटरनेट',
      'tile_scan': 'फ़ोटो लें',
      'tile_more': 'और',
      'home_subtitle': 'शुरू करने के लिए कोई बटन दबाएँ',
      'crop_status_none': 'कोई फ़सल नहीं चुनी - जोड़ने के लिए दबाएँ',
      'crop_sown': 'बुवाई',
      'crop_day': 'दिन',
      'language_title': 'भाषा चुनें',
      'language_hint': 'पूरा ऐप इसी भाषा में बदल जाएगा।',
      'language_readaloud': 'पढ़कर सुनाएँ',
      'language_readaloud_hint':
          'यह चालू होने पर हर पन्ना आपको पढ़कर सुनाया जा सकता है। किसी भी पन्ने पर स्पीकर दबाएँ।',
      'language_saved': 'भाषा सहेजी गई',
      'guide_title': 'मार्गदर्शन',
      'guide_intro': 'एक बूँद स्प्रेयर मॉड्यूल चलाने के छोटे वीडियो और चरण।',
      'guide_video_placeholder': 'वीडियो जल्द आएगा',
      'guide_video_placeholder_body':
          'इस चरण का वीडियो अभी जोड़ा नहीं गया है। नीचे लिखे चरणों में वही बात है।',
      'guide_steps': 'चरण',
      'guide_attach_title': 'मॉड्यूल को छिड़काव टंकी पर लगाना',
      'guide_clean_title': 'नोज़ल की सफ़ाई',
      'guide_valve_title': 'वाल्व बदलना',
      'guide_battery_title': 'बैटरी चार्ज करना और जाँचना',
      'guide_safety_title': 'छिड़काव के समय सुरक्षा',
      'offline_title': 'बिना इंटरनेट',
      'offline_explain':
          'यह ऐप बिना इंटरनेट पूरा चलता है। आपकी फ़ोटो इसी फ़ोन में रहती हैं।',
      'offline_stored': 'इस फ़ोन में रखी फ़ोटो',
      'offline_pending': 'भेजने के लिए तैयार',
      'offline_storage_used': 'इस्तेमाल की गई जगह',
      'offline_no_upload_yet':
          'एक बूँद सर्वर पर भेजना अभी चालू नहीं है। कुछ भी इस फ़ोन से बाहर नहीं जाता।',
      'offline_open_gallery': 'मेरी फ़ोटो देखें',
      'scan_title': 'फ़ोटो लें',
      'scan_instruction':
          'फ़ोन को पौधे से लगभग एक हाथ ऊपर, सीधे नीचे की ओर रखें। पौधे को बीच में रखें और आसपास की मिट्टी भी दिखने दें।',
      'scan_capture': 'फ़ोटो लें',
      'scan_pick': 'सहेजी हुई फ़ोटो चुनें',
      'scan_retake': 'फिर से लें',
      'scan_analysing': 'फ़ोटो देखी जा रही है...',
      'scan_result_title': 'हमारे अनुसार यह है',
      'scan_confidence': 'भरोसा',
      'scan_is_this_right': 'क्या यह सही है?',
      'scan_yes_correct': 'हाँ, सही है',
      'scan_no_wrong': 'नहीं, मैं ठीक करूँ',
      'scan_pick_label': 'सही नाम चुनें',
      'scan_other_label': 'कोई और / मुझे नहीं पता',
      'scan_save': 'फ़ोटो सहेजें',
      'scan_saved': 'इस फ़ोन में सहेजी गई',
      'scan_no_camera': 'इस फ़ोन में कैमरा नहीं मिला।',
      'scan_permission_denied':
          'ऐप को कैमरे की अनुमति चाहिए। सेटिंग्स खोलकर कैमरा चालू करें।',
      'scan_model_missing':
          'अभी कोई प्रशिक्षित मॉडल नहीं लगा है, इसलिए यह नाम सिर्फ़ एक नमूना है। आपकी फ़ोटो फिर भी सहेजी गई है और काम की है।',
      'gallery_title': 'मेरी फ़ोटो',
      'gallery_empty': 'अभी कोई फ़ोटो नहीं। फ़ोटो लें से जोड़ें।',
      'gallery_delete': 'मिटाएँ',
      'gallery_delete_confirm': 'यह फ़ोटो मिटाएँ?',
      'gallery_label': 'नाम',
      'gallery_taken': 'कब ली',
      'more_title': 'और',
      'more_crop': 'मेरी फ़सल',
      'more_about': 'एक बूँद के बारे में',
      'more_storage': 'जगह',
      'more_reset': 'ऐप रीसेट करें',
      'more_reset_confirm':
          'इससे इस फ़ोन की हर फ़ोटो और सेटिंग मिट जाएगी। यह वापस नहीं आएगा।',
      'crop_title': 'मेरी फ़सल',
      'crop_name': 'फ़सल का नाम',
      'crop_sowing_date': 'बुवाई की तारीख़',
      'crop_pick_date': 'तारीख़ चुनें',
      'crop_save': 'सहेजें',
      'common_cancel': 'रद्द करें',
      'common_delete': 'मिटाएँ',
      'common_ok': 'ठीक है',
      'common_back': 'वापस',
      'common_saved': 'सहेजा गया',
      'common_speak': 'यह पन्ना पढ़कर सुनाएँ',
      'common_stop': 'रोकें',
    },
    'mr': <String, String>{
      'crop_cotton': 'कापूस',
      'crop_onion': 'कांदा',
      'crop_chilli': 'मिरची',
      'crop_mustard': 'मोहरी',
      'crop_chickpea': 'हरभरा',
      'wd_table_title': 'या तणाचे औषध, पिकानुसार',
      'wd_find_your_crop':
          'या यादीत तुमचे पीक शोधा. तुमचे पीक इथे नसेल, तर सर्वात जवळचे पीक फक्त एक अंदाज आहे - खरेदीपूर्वी डब्यावरचे लेबल वाचा.',
      'wd_timing_pendimethalin':
          'उगवणीपूर्वी, पेरणीच्या २ दिवसांत, ओलसर जमिनीवर आणि तण वर येण्याआधी. आधीच उगवलेले तण यामुळे मरत नाही.',
      'wd_timing_pendimethalin_transplant':
          'उगवणीपूर्वी, लागवडीच्या ० ते ४ दिवसांत, तण वर येण्याआधी. आधीच उगवलेले तण यामुळे मरत नाही.',
      'crop_maize': 'मका',
      'crop_sugarcane': 'ऊस',
      'crop_potato': 'बटाटा',
      'wd_timing_maize':
          'उगवणीपूर्वी, पेरणीच्या २ ते ३ दिवसांत, ओलसर जमिनीवर. किंवा उगवणीनंतर लवकर, पेरणीनंतर २० दिवसांपर्यंत, तणाला २ ते ३ पाने असताना.',
      'wd_timing_sugarcane':
          'उगवणीपूर्वी, लागवडीच्या ३ दिवसांत, ओलसर जमिनीवर.',
      'wd_timing_potato':
          'उगवणीपूर्वी, लागवडीनंतर ३ ते ४ दिवसांनी, पीक वर येण्याआधी.',
      'wd_note_atrazine':
          'जमीन ओलसर असावी. वाळूची जमीन किंवा कमी सेंद्रिय पदार्थ असलेली जमीन असेल तर वापरू नका - पिकालाच नुकसान होऊ शकते. हलक्या जमिनीत कमी मात्रा घ्या.',
      'care_callee': 'एक बूँद मदत',
      'care_calling': 'कॉल लागत आहे...',
      'care_ringing': 'घंटी वाजत आहे...',
      'care_end_call': 'कॉल संपवा',
      // --- Customer care ---
      'tile_care': 'मदत',
      'care_title': 'ग्राहक मदत',
      'care_intro': 'काही चालत नाही, की समजत नाही? एक बूँद टीमशी बोला.',
      'care_call': 'आम्हाला फोन करा',
      'care_whatsapp': 'व्हॉट्सअ‍ॅपवर संदेश पाठवा',
      'care_email': 'आम्हाला ईमेल करा',
      'care_hours': 'फोन: सकाळी ९ ते संध्याकाळी ७, सोमवार ते शनिवार',
      'care_copied': 'कॉपी झाले',
      'care_copy_hint': 'कॉपी करण्यासाठी दाबून ठेवा',
      'care_no_dialer': 'या फोनवरून कॉल होत नाही. आमचा नंबर वर लिहिला आहे.',
      'care_no_email': 'ईमेल अ‍ॅप सापडले नाही. आमचा पत्ता वर लिहिला आहे.',
      'care_no_whatsapp': 'या फोनमध्ये व्हॉट्सअ‍ॅप सापडले नाही.',
      'care_network_note':
          'फोन आणि ईमेलसाठी नेटवर्क लागते. अ‍ॅपमधले बाकी सर्व इंटरनेटशिवाय चालते.',
      // --- Weedicide advice ---
      'wd_title': 'हे बरोबर असेल तर हे फवारा',
      'wd_for_crop': 'तुमच्या पिकासाठी',
      'wd_product': 'तणनाशक',
      'wd_sold_as': 'बाजारातले नाव',
      'wd_dose_acre': 'एकरी मात्रा',
      'wd_dose_litre': 'प्रति लिटर पाणी',
      'wd_dose_tank': 'एका १५ लिटर पंपात',
      'wd_water': 'एकरी पाणी',
      'wd_when': 'कधी फवारावे',
      'wd_safety_title': 'फवारणीपूर्वी',
      'wd_safety_ppe':
          'मास्क, हातमोजे आणि पूर्ण बाह्यांचे कपडे घाला, आणि डोळे झाका.',
      'wd_safety_wind':
          'जोरदार वाऱ्यात, दिवसाच्या सर्वाधिक उन्हात, किंवा सहा तासांत पाऊस येण्याची शक्यता असेल तर फवारू नका.',
      'wd_safety_label':
          'डब्यावरचे लेबल वाचा. शेवटचा शब्द लेबलचा आहे, या अ‍ॅपचा नाही.',
      'wd_safety_confirm':
          'खरेदी करण्यापूर्वी औषध आणि मात्रा तुमच्या दुकानदाराकडून किंवा जवळच्या केव्हीकेकडून पक्की करा.',
      'wd_no_crop':
          'स्पष्ट उत्तरासाठी तुमचे पीक निवडा. योग्य औषध तुम्ही काय पेरले आहे यावर अवलंबून असते, आणि चुकीचे औषध पीक मारू शकते - तोपर्यंत खाली प्रत्येक पीक दिले आहे.',
      'wd_set_crop': 'माझे पीक निवडा',
      'wd_unknown_crop':
          'तुमचे पीक अजून आमच्या यादीत नाही. खाली प्रत्येक तपासलेल्या पिकाचे औषध दिले आहे - तुमच्या पिकाशी सर्वात जवळचे निवडा.',
      'wd_none_for_weed': 'या तणासाठी आमच्याकडे अजून तपासलेले औषध नाही.',
      'wd_mix_metsulfuron':
          'एका पंपासाठी ही मात्रा तोलण्याइतकी नाही. पूर्ण ८ ग्रॅमचे पाकीट १ लिटर पाण्यात विरघळवा, नंतर त्या मिश्रणाचे ७५ मिलिलिटर प्रत्येक १५ लिटर पंपात टाका.',
      'wd_timing_soybean':
          'उगवणीनंतर लवकर, पेरणीनंतर १५ ते २० दिवसांनी, तणाला २ ते ४ पाने असताना.',
      'wd_timing_groundnut':
          'उगवणीनंतर लवकर, पेरणीनंतर १५ ते २० दिवसांनी, तणाला २ ते ४ पाने असताना.',
      'wd_timing_pulses':
          'उगवणीनंतर लवकर, पेरणीनंतर १५ ते २० दिवसांनी, तणाला २ ते ४ पाने असताना.',
      'wd_timing_wheat':
          'पेरणीनंतर २५ ते ३५ दिवसांनी, तणाला ३ ते ४ पाने असताना, पहिल्या पाण्यानंतर.',
      'crop_soybean': 'सोयाबीन',
      'crop_groundnut': 'भुईमूग',
      'crop_pulses': 'उडीद, मूग किंवा तूर',
      'crop_wheat': 'गहू',
      'app_name': 'एक बूँद',
      'tile_language': 'भाषा',
      'tile_info': 'मार्गदर्शन',
      'tile_offline': 'इंटरनेटशिवाय',
      'tile_scan': 'फोटो काढा',
      'tile_more': 'आणखी',
      'home_subtitle': 'सुरू करण्यासाठी बटण दाबा',
      'crop_status_none': 'पीक निवडलेले नाही - जोडण्यासाठी दाबा',
      'crop_sown': 'पेरणी',
      'crop_day': 'दिवस',
      'language_title': 'भाषा निवडा',
      'language_hint': 'संपूर्ण अ‍ॅप याच भाषेत बदलेल.',
      'language_readaloud': 'वाचून दाखवा',
      'language_readaloud_hint':
          'हे चालू असल्यास प्रत्येक पान तुम्हाला वाचून दाखवले जाईल. कोणत्याही पानावर स्पीकर दाबा.',
      'language_saved': 'भाषा जतन केली',
      'guide_title': 'मार्गदर्शन',
      'guide_intro':
          'एक बूँद फवारणी मॉड्यूल वापरण्याचे छोटे व्हिडिओ आणि पायऱ्या.',
      'guide_video_placeholder': 'व्हिडिओ लवकरच',
      'guide_video_placeholder_body':
          'या पायरीचा व्हिडिओ अद्याप जोडलेला नाही. खालील लिहिलेल्या पायऱ्यांत तेच सांगितले आहे.',
      'guide_steps': 'पायऱ्या',
      'guide_attach_title': 'मॉड्यूल फवारणी पंपाला जोडणे',
      'guide_clean_title': 'नोझल साफ करणे',
      'guide_valve_title': 'व्हॉल्व्ह बदलणे',
      'guide_battery_title': 'बॅटरी चार्ज करणे आणि तपासणे',
      'guide_safety_title': 'फवारणीच्या वेळी सुरक्षा',
      'offline_title': 'इंटरनेटशिवाय',
      'offline_explain':
          'हे अ‍ॅप इंटरनेटशिवाय पूर्ण चालते. तुमचे फोटो याच फोनमध्ये राहतात.',
      'offline_stored': 'या फोनमधील फोटो',
      'offline_pending': 'पाठवण्यासाठी तयार',
      'offline_storage_used': 'वापरलेली जागा',
      'offline_no_upload_yet':
          'एक बूँद सर्व्हरवर पाठवणे अद्याप चालू नाही. काहीही या फोनबाहेर जात नाही.',
      'offline_open_gallery': 'माझे फोटो पहा',
      'scan_title': 'फोटो काढा',
      'scan_instruction':
          'फोन रोपापासून साधारण एक हात वर, सरळ खाली रोखून धरा. रोप मध्यभागी ठेवा आणि आजूबाजूची माती दिसू द्या.',
      'scan_capture': 'फोटो काढा',
      'scan_pick': 'जतन केलेला फोटो निवडा',
      'scan_retake': 'पुन्हा काढा',
      'scan_analysing': 'फोटो तपासत आहे...',
      'scan_result_title': 'आमच्या मते हे आहे',
      'scan_confidence': 'खात्री',
      'scan_is_this_right': 'हे बरोबर आहे का?',
      'scan_yes_correct': 'होय, बरोबर',
      'scan_no_wrong': 'नाही, मी दुरुस्त करतो',
      'scan_pick_label': 'बरोबर नाव निवडा',
      'scan_other_label': 'दुसरे / मला माहीत नाही',
      'scan_save': 'फोटो जतन करा',
      'scan_saved': 'या फोनमध्ये जतन केले',
      'scan_no_camera': 'या फोनमध्ये कॅमेरा सापडला नाही.',
      'scan_permission_denied':
          'अ‍ॅपला कॅमेऱ्याची परवानगी हवी. सेटिंग्ज उघडून कॅमेरा चालू करा.',
      'scan_model_missing':
          'अद्याप प्रशिक्षित मॉडेल बसवलेले नाही, त्यामुळे हे नाव फक्त नमुना आहे. तुमचा फोटो तरीही जतन झाला आहे आणि उपयोगी आहे.',
      'gallery_title': 'माझे फोटो',
      'gallery_empty': 'अद्याप फोटो नाहीत. फोटो काढा मधून जोडा.',
      'gallery_delete': 'हटवा',
      'gallery_delete_confirm': 'हा फोटो हटवायचा?',
      'gallery_label': 'नाव',
      'gallery_taken': 'कधी काढला',
      'more_title': 'आणखी',
      'more_crop': 'माझे पीक',
      'more_about': 'एक बूँद विषयी',
      'more_storage': 'जागा',
      'more_reset': 'अ‍ॅप रीसेट करा',
      'more_reset_confirm':
          'यामुळे या फोनमधील प्रत्येक फोटो आणि सेटिंग मिटेल. हे परत येणार नाही.',
      'crop_title': 'माझे पीक',
      'crop_name': 'पिकाचे नाव',
      'crop_sowing_date': 'पेरणीची तारीख',
      'crop_pick_date': 'तारीख निवडा',
      'crop_save': 'जतन करा',
      'common_cancel': 'रद्द करा',
      'common_delete': 'हटवा',
      'common_ok': 'ठीक आहे',
      'common_back': 'मागे',
      'common_saved': 'जतन केले',
      'common_speak': 'हे पान वाचून दाखवा',
      'common_stop': 'थांबवा',
    },
    'te': <String, String>{
      'crop_cotton': 'పత్తి',
      'crop_onion': 'ఉల్లి',
      'crop_chilli': 'మిర్చి',
      'crop_mustard': 'ఆవాలు',
      'crop_chickpea': 'శనగ',
      'wd_table_title': 'ఈ కలుపుకు మందు, పంట వారీగా',
      'wd_find_your_crop':
          'ఈ జాబితాలో మీ పంటను కనుగొనండి. మీ పంట ఇక్కడ లేకపోతే, దగ్గరి పంట కేవలం ఒక సూచన మాత్రమే - కొనే ముందు డబ్బాపై లేబుల్ చదవండి.',
      'wd_timing_pendimethalin':
          'మొలక రాకముందు, విత్తిన 2 రోజులలోపు, తడి నేలపై మరియు కలుపు పైకి రాకముందు. అప్పటికే పెరిగిన కలుపు దీనితో చావదు.',
      'wd_timing_pendimethalin_transplant':
          'మొలక రాకముందు, నాటిన 0 నుండి 4 రోజులలోపు, కలుపు పైకి రాకముందు. అప్పటికే పెరిగిన కలుపు దీనితో చావదు.',
      'crop_maize': 'మొక్కజొన్న',
      'crop_sugarcane': 'చెరకు',
      'crop_potato': 'బంగాళాదుంప',
      'wd_timing_maize':
          'మొలక రాకముందు, విత్తిన 2 నుండి 3 రోజులలోపు, తడి నేలపై. లేదా మొలక వచ్చిన వెంటనే, విత్తిన 20 రోజుల వరకు, కలుపుకు 2 నుండి 3 ఆకులు ఉన్నప్పుడు.',
      'wd_timing_sugarcane':
          'మొలక రాకముందు, నాటిన 3 రోజులలోపు, తడి నేలపై.',
      'wd_timing_potato':
          'మొలక రాకముందు, నాటిన 3 నుండి 4 రోజుల తరువాత, పంట పైకి రాకముందు.',
      'wd_note_atrazine':
          'నేల తడిగా ఉండాలి. ఇసుక నేలలో లేదా సేంద్రియ పదార్థం తక్కువ ఉన్న నేలలో వాడవద్దు - పంటకే నష్టం కలగవచ్చు. తేలికపాటి నేలలో తక్కువ మోతాదు వాడండి.',
      'care_callee': 'ఏక్ బూంద్ సహాయం',
      'care_calling': 'కాల్ చేస్తోంది...',
      'care_ringing': 'రింగ్ అవుతోంది...',
      'care_end_call': 'కాల్ ముగించండి',
      // --- Customer care ---
      'tile_care': 'సహాయం',
      'care_title': 'కస్టమర్ సహాయం',
      'care_intro':
          'ఏదైనా పని చేయడం లేదా, అర్థం కావడం లేదా? ఏక్ బూంద్ టీమ్‌తో మాట్లాడండి.',
      'care_call': 'మాకు ఫోన్ చేయండి',
      'care_whatsapp': 'వాట్సాప్‌లో సందేశం పంపండి',
      'care_email': 'మాకు ఈమెయిల్ చేయండి',
      'care_hours': 'ఫోన్: ఉదయం 9 నుండి సాయంత్రం 7 వరకు, సోమవారం నుండి శనివారం',
      'care_copied': 'కాపీ అయింది',
      'care_copy_hint': 'కాపీ చేయడానికి నొక్కి పట్టుకోండి',
      'care_no_dialer': 'ఈ ఫోన్ నుండి కాల్ చేయలేరు. మా నంబర్ పైన రాసి ఉంది.',
      'care_no_email': 'ఈమెయిల్ యాప్ కనిపించలేదు. మా చిరునామా పైన రాసి ఉంది.',
      'care_no_whatsapp': 'ఈ ఫోన్‌లో వాట్సాప్ కనిపించలేదు.',
      'care_network_note':
          'ఫోన్ మరియు ఈమెయిల్‌కు నెట్‌వర్క్ కావాలి. యాప్‌లో మిగిలినదంతా ఇంటర్నెట్ లేకుండా పనిచేస్తుంది.',
      // --- Weedicide advice ---
      'wd_title': 'ఇది సరైనదైతే ఇది పిచికారీ చేయండి',
      'wd_for_crop': 'మీ పంటకు',
      'wd_product': 'కలుపు మందు',
      'wd_sold_as': 'మార్కెట్‌లో పేరు',
      'wd_dose_acre': 'ఎకరానికి మోతాదు',
      'wd_dose_litre': 'లీటరు నీటికి',
      'wd_dose_tank': 'ఒక 15 లీటర్ ట్యాంక్‌లో',
      'wd_water': 'ఎకరానికి నీరు',
      'wd_when': 'ఎప్పుడు పిచికారీ చేయాలి',
      'wd_safety_title': 'పిచికారీకి ముందు',
      'wd_safety_ppe':
          'మాస్క్, చేతి తొడుగులు, పూర్తి చేతుల దుస్తులు వేసుకోండి, కళ్ళు కప్పుకోండి.',
      'wd_safety_wind':
          'గాలి ఎక్కువగా ఉన్నప్పుడు, రోజులో ఎండ ఎక్కువగా ఉన్నప్పుడు, లేదా ఆరు గంటల్లో వర్షం వచ్చే సూచన ఉన్నప్పుడు పిచికారీ చేయవద్దు.',
      'wd_safety_label':
          'డబ్బాపై ఉన్న లేబుల్ చదవండి. చివరి మాట లేబుల్‌దే, ఈ యాప్‌ది కాదు.',
      'wd_safety_confirm':
          'కొనే ముందు మందు మరియు మోతాదును మీ డీలర్ లేదా దగ్గరి కేవీకేతో నిర్ధారించుకోండి.',
      'wd_no_crop':
          'స్పష్టమైన సమాధానం కోసం మీ పంటను ఎంచుకోండి. సరైన మందు మీరు ఏమి విత్తారో దానిపై ఆధారపడి ఉంటుంది, తప్పు మందు పంటను చంపేస్తుంది - అప్పటివరకు కింద ప్రతి పంట ఇవ్వబడింది.',
      'wd_set_crop': 'నా పంటను ఎంచుకోండి',
      'wd_unknown_crop':
          'మీ పంట ఇంకా మా జాబితాలో లేదు. కింద ప్రతి పరిశీలించిన పంటకు మందు ఇవ్వబడింది - మీ పంటకు దగ్గరగా ఉన్నదాన్ని ఎంచుకోండి.',
      'wd_none_for_weed': 'ఈ కలుపుకు మా వద్ద ఇంకా పరిశీలించిన మందు లేదు.',
      'wd_mix_metsulfuron':
          'ఒక ట్యాంక్‌కు ఈ మోతాదు తూచడానికి చాలా తక్కువ. మొత్తం 8 గ్రాముల పాకెట్‌ను 1 లీటరు నీటిలో కరిగించి, ఆ మిశ్రమం 75 మిల్లీలీటర్లు ప్రతి 15 లీటర్ ట్యాంక్‌లో కలపండి.',
      'wd_timing_soybean':
          'మొలక వచ్చిన వెంటనే, విత్తిన 15 నుండి 20 రోజుల తరువాత, కలుపుకు 2 నుండి 4 ఆకులు ఉన్నప్పుడు.',
      'wd_timing_groundnut':
          'మొలక వచ్చిన వెంటనే, విత్తిన 15 నుండి 20 రోజుల తరువాత, కలుపుకు 2 నుండి 4 ఆకులు ఉన్నప్పుడు.',
      'wd_timing_pulses':
          'మొలక వచ్చిన వెంటనే, విత్తిన 15 నుండి 20 రోజుల తరువాత, కలుపుకు 2 నుండి 4 ఆకులు ఉన్నప్పుడు.',
      'wd_timing_wheat':
          'విత్తిన 25 నుండి 35 రోజుల తరువాత, కలుపుకు 3 నుండి 4 ఆకులు ఉన్నప్పుడు, మొదటి నీటి తరువాత.',
      'crop_soybean': 'సోయాబీన్',
      'crop_groundnut': 'వేరుశనగ',
      'crop_pulses': 'మినుము, పెసర లేదా కంది',
      'crop_wheat': 'గోధుమ',
      'app_name': 'ఏక్ బూంద్',
      'tile_language': 'భాష',
      'tile_info': 'మార్గదర్శి',
      'tile_offline': 'ఇంటర్నెట్ లేకుండా',
      'tile_scan': 'ఫోటో తీయండి',
      'tile_more': 'మరిన్ని',
      'home_subtitle': 'ప్రారంభించడానికి ఒక బటన్ నొక్కండి',
      'crop_status_none': 'పంట ఎంచుకోలేదు - జోడించడానికి నొక్కండి',
      'crop_sown': 'విత్తనం',
      'crop_day': 'రోజు',
      'language_title': 'భాష ఎంచుకోండి',
      'language_hint': 'యాప్ మొత్తం ఈ భాషలోకి మారుతుంది.',
      'language_readaloud': 'చదివి వినిపించు',
      'language_readaloud_hint':
          'ఇది ఆన్‌లో ఉంటే ప్రతి పేజీ మీకు చదివి వినిపిస్తుంది. ఏ పేజీలోనైనా స్పీకర్ నొక్కండి.',
      'language_saved': 'భాష భద్రపరచబడింది',
      'guide_title': 'మార్గదర్శి',
      'guide_intro':
          'ఏక్ బూంద్ స్ప్రేయర్ మాడ్యూల్ వాడటానికి చిన్న వీడియోలు మరియు దశలు.',
      'guide_video_placeholder': 'వీడియో త్వరలో',
      'guide_video_placeholder_body':
          'ఈ దశకు వీడియో ఇంకా జోడించలేదు. కింద రాసిన దశల్లో అదే విషయం ఉంది.',
      'guide_steps': 'దశలు',
      'guide_attach_title': 'మాడ్యూల్‌ను స్ప్రే ట్యాంక్‌కు అమర్చడం',
      'guide_clean_title': 'నాజిల్ శుభ్రం చేయడం',
      'guide_valve_title': 'వాల్వ్ మార్చడం',
      'guide_battery_title': 'బ్యాటరీ ఛార్జ్ చేయడం మరియు తనిఖీ',
      'guide_safety_title': 'స్ప్రే చేసేటప్పుడు భద్రత',
      'offline_title': 'ఇంటర్నెట్ లేకుండా',
      'offline_explain':
          'ఈ యాప్ ఇంటర్నెట్ లేకుండా పూర్తిగా పనిచేస్తుంది. మీ ఫోటోలు ఈ ఫోన్‌లోనే ఉంటాయి.',
      'offline_stored': 'ఈ ఫోన్‌లో ఉన్న ఫోటోలు',
      'offline_pending': 'పంపడానికి సిద్ధం',
      'offline_storage_used': 'వాడిన స్థలం',
      'offline_no_upload_yet':
          'ఏక్ బూంద్ సర్వర్‌కు పంపడం ఇంకా ఆన్ చేయలేదు. ఏదీ ఈ ఫోన్ నుండి బయటకు వెళ్లదు.',
      'offline_open_gallery': 'నా ఫోటోలు చూడండి',
      'scan_title': 'ఫోటో తీయండి',
      'scan_instruction':
          'ఫోన్‌ను మొక్క నుండి సుమారు ఒక చేయి ఎత్తులో, నేరుగా కిందికి చూపిస్తూ పట్టుకోండి. మొక్కను మధ్యలో ఉంచి, చుట్టూ కొంత నేల కనిపించనివ్వండి.',
      'scan_capture': 'ఫోటో తీయండి',
      'scan_pick': 'భద్రపరిచిన ఫోటోను ఎంచుకోండి',
      'scan_retake': 'మళ్ళీ తీయండి',
      'scan_analysing': 'ఫోటోను చూస్తున్నాం...',
      'scan_result_title': 'మా అంచనా ప్రకారం ఇది',
      'scan_confidence': 'నమ్మకం',
      'scan_is_this_right': 'ఇది సరైనదా?',
      'scan_yes_correct': 'అవును, సరైనది',
      'scan_no_wrong': 'కాదు, నేను సరిచేస్తాను',
      'scan_pick_label': 'సరైన పేరు ఎంచుకోండి',
      'scan_other_label': 'ఇతరం / నాకు తెలియదు',
      'scan_save': 'ఫోటో భద్రపరచండి',
      'scan_saved': 'ఈ ఫోన్‌లో భద్రపరచబడింది',
      'scan_no_camera': 'ఈ ఫోన్‌లో కెమెరా కనిపించలేదు.',
      'scan_permission_denied':
          'యాప్‌కు కెమెరా అనుమతి కావాలి. సెట్టింగ్స్ తెరిచి కెమెరాను అనుమతించండి.',
      'scan_model_missing':
          'ఇంకా శిక్షణ పొందిన మోడల్ అమర్చలేదు, కాబట్టి ఈ పేరు కేవలం నమూనా. మీ ఫోటో అయినా భద్రపరచబడింది మరియు ఉపయోగపడుతుంది.',
      'gallery_title': 'నా ఫోటోలు',
      'gallery_empty': 'ఇంకా ఫోటోలు లేవు. ఫోటో తీయండి ద్వారా జోడించండి.',
      'gallery_delete': 'తొలగించు',
      'gallery_delete_confirm': 'ఈ ఫోటోను తొలగించాలా?',
      'gallery_label': 'పేరు',
      'gallery_taken': 'ఎప్పుడు తీశారు',
      'more_title': 'మరిన్ని',
      'more_crop': 'నా పంట',
      'more_about': 'ఏక్ బూంద్ గురించి',
      'more_storage': 'స్థలం',
      'more_reset': 'యాప్ రీసెట్ చేయండి',
      'more_reset_confirm':
          'ఇది ఈ ఫోన్‌లోని ప్రతి ఫోటో మరియు సెట్టింగ్‌ను తొలగిస్తుంది. ఇది తిరిగి రాదు.',
      'crop_title': 'నా పంట',
      'crop_name': 'పంట పేరు',
      'crop_sowing_date': 'విత్తిన తేదీ',
      'crop_pick_date': 'తేదీ ఎంచుకోండి',
      'crop_save': 'భద్రపరచు',
      'common_cancel': 'రద్దు',
      'common_delete': 'తొలగించు',
      'common_ok': 'సరే',
      'common_back': 'వెనుకకు',
      'common_saved': 'భద్రపరచబడింది',
      'common_speak': 'ఈ పేజీని చదివి వినిపించు',
      'common_stop': 'ఆపు',
    },
    'kn': <String, String>{
      'crop_cotton': 'ಹತ್ತಿ',
      'crop_onion': 'ಈರುಳ್ಳಿ',
      'crop_chilli': 'ಮೆಣಸಿನಕಾಯಿ',
      'crop_mustard': 'ಸಾಸಿವೆ',
      'crop_chickpea': 'ಕಡಲೆ',
      'wd_table_title': 'ಈ ಕಳೆಗೆ ಔಷಧ, ಬೆಳೆವಾರು',
      'wd_find_your_crop':
          'ಈ ಪಟ್ಟಿಯಲ್ಲಿ ನಿಮ್ಮ ಬೆಳೆಯನ್ನು ಹುಡುಕಿ. ನಿಮ್ಮ ಬೆಳೆ ಇಲ್ಲಿ ಇಲ್ಲದಿದ್ದರೆ, ಹತ್ತಿರದ ಬೆಳೆ ಕೇವಲ ಒಂದು ಸೂಚನೆ ಮಾತ್ರ - ಕೊಳ್ಳುವ ಮೊದಲು ಡಬ್ಬದ ಲೇಬಲ್ ಓದಿ.',
      'wd_timing_pendimethalin':
          'ಮೊಳಕೆ ಬರುವ ಮೊದಲು, ಬಿತ್ತನೆಯ 2 ದಿನಗಳೊಳಗೆ, ಒದ್ದೆ ಮಣ್ಣಿನ ಮೇಲೆ ಮತ್ತು ಕಳೆ ಮೇಲೆ ಬರುವ ಮೊದಲು. ಈಗಾಗಲೇ ಬೆಳೆದ ಕಳೆ ಇದರಿಂದ ಸಾಯುವುದಿಲ್ಲ.',
      'wd_timing_pendimethalin_transplant':
          'ಮೊಳಕೆ ಬರುವ ಮೊದಲು, ನಾಟಿ ಮಾಡಿದ 0 ರಿಂದ 4 ದಿನಗಳೊಳಗೆ, ಕಳೆ ಮೇಲೆ ಬರುವ ಮೊದಲು. ಈಗಾಗಲೇ ಬೆಳೆದ ಕಳೆ ಇದರಿಂದ ಸಾಯುವುದಿಲ್ಲ.',
      'crop_maize': 'ಮೆಕ್ಕೆಜೋಳ',
      'crop_sugarcane': 'ಕಬ್ಬು',
      'crop_potato': 'ಆಲೂಗಡ್ಡೆ',
      'wd_timing_maize':
          'ಮೊಳಕೆ ಬರುವ ಮೊದಲು, ಬಿತ್ತನೆಯ 2 ರಿಂದ 3 ದಿನಗಳೊಳಗೆ, ಒದ್ದೆ ಮಣ್ಣಿನ ಮೇಲೆ. ಅಥವಾ ಮೊಳಕೆ ಬಂದ ಕೂಡಲೇ, ಬಿತ್ತನೆಯ 20 ದಿನಗಳವರೆಗೆ, ಕಳೆಗೆ 2 ರಿಂದ 3 ಎಲೆ ಇದ್ದಾಗ.',
      'wd_timing_sugarcane':
          'ಮೊಳಕೆ ಬರುವ ಮೊದಲು, ನಾಟಿ ಮಾಡಿದ 3 ದಿನಗಳೊಳಗೆ, ಒದ್ದೆ ಮಣ್ಣಿನ ಮೇಲೆ.',
      'wd_timing_potato':
          'ಮೊಳಕೆ ಬರುವ ಮೊದಲು, ನಾಟಿ ಮಾಡಿದ 3 ರಿಂದ 4 ದಿನಗಳ ನಂತರ, ಬೆಳೆ ಮೇಲೆ ಬರುವ ಮೊದಲು.',
      'wd_note_atrazine':
          'ಮಣ್ಣು ಒದ್ದೆಯಾಗಿರಬೇಕು. ಮರಳು ಮಣ್ಣಿನಲ್ಲಿ ಅಥವಾ ಸಾವಯವ ಅಂಶ ಕಡಿಮೆ ಇರುವ ಮಣ್ಣಿನಲ್ಲಿ ಬಳಸಬೇಡಿ - ಬೆಳೆಗೇ ಹಾನಿಯಾಗಬಹುದು. ಹಗುರ ಮಣ್ಣಿನಲ್ಲಿ ಕಡಿಮೆ ಪ್ರಮಾಣ ಬಳಸಿ.',
      'care_callee': 'ಏಕ್ ಬೂಂದ್ ಸಹಾಯ',
      'care_calling': 'ಕರೆ ಮಾಡುತ್ತಿದೆ...',
      'care_ringing': 'ರಿಂಗ್ ಆಗುತ್ತಿದೆ...',
      'care_end_call': 'ಕರೆ ಕೊನೆಗೊಳಿಸಿ',
      'app_name': 'ಏಕ್ ಬೂಂದ್',
      'tile_language': 'ಭಾಷೆ',
      'tile_info': 'ಮಾರ್ಗದರ್ಶಿ',
      'tile_offline': 'ಇಂಟರ್ನೆಟ್ ಇಲ್ಲದೆ',
      'tile_scan': 'ಫೋಟೋ ತೆಗೆಯಿರಿ',
      'tile_more': 'ಇನ್ನಷ್ಟು',
      'home_subtitle': 'ಪ್ರಾರಂಭಿಸಲು ಯಾವುದೇ ಬಟನ್ ಒತ್ತಿರಿ',
      'crop_status_none': 'ಬೆಳೆ ಆಯ್ಕೆ ಮಾಡಿಲ್ಲ - ಸೇರಿಸಲು ಒತ್ತಿರಿ',
      'crop_sown': 'ಬಿತ್ತನೆ',
      'crop_day': 'ದಿನ',
      'language_title': 'ಭಾಷೆ ಆಯ್ಕೆ ಮಾಡಿ',
      'language_hint': 'ಇಡೀ ಆ್ಯಪ್ ಇದೇ ಭಾಷೆಗೆ ಬದಲಾಗುತ್ತದೆ.',
      'language_readaloud': 'ಓದಿ ಹೇಳು',
      'language_readaloud_hint':
          'ಇದು ಚಾಲೂ ಇದ್ದಾಗ ಪ್ರತಿ ಪುಟವನ್ನು ನಿಮಗೆ ಓದಿ ಹೇಳಲಾಗುತ್ತದೆ. ಯಾವುದೇ ಪುಟದಲ್ಲಿ ಸ್ಪೀಕರ್ ಒತ್ತಿರಿ.',
      'language_saved': 'ಭಾಷೆ ಉಳಿಸಲಾಗಿದೆ',
      'guide_title': 'ಮಾರ್ಗದರ್ಶಿ',
      'guide_intro':
          'ಏಕ್ ಬೂಂದ್ ಸಿಂಪರಣೆ ಮಾಡ್ಯೂಲ್ ಬಳಸಲು ಸಣ್ಣ ವೀಡಿಯೊಗಳು ಮತ್ತು ಹಂತಗಳು.',
      'guide_video_placeholder': 'ವೀಡಿಯೊ ಶೀಘ್ರದಲ್ಲೇ',
      'guide_video_placeholder_body':
          'ಈ ಹಂತದ ವೀಡಿಯೊ ಇನ್ನೂ ಸೇರಿಸಿಲ್ಲ. ಕೆಳಗೆ ಬರೆದ ಹಂತಗಳಲ್ಲಿ ಅದೇ ವಿಷಯ ಇದೆ.',
      'guide_steps': 'ಹಂತಗಳು',
      'guide_attach_title': 'ಮಾಡ್ಯೂಲ್ ಅನ್ನು ಸಿಂಪರಣೆ ಟ್ಯಾಂಕ್‌ಗೆ ಜೋಡಿಸುವುದು',
      'guide_clean_title': 'ನಾಜಲ್ ಸ್ವಚ್ಛ ಮಾಡುವುದು',
      'guide_valve_title': 'ವಾಲ್ವ್ ಬದಲಾಯಿಸುವುದು',
      'guide_battery_title': 'ಬ್ಯಾಟರಿ ಚಾರ್ಜ್ ಮಾಡುವುದು ಮತ್ತು ಪರಿಶೀಲಿಸುವುದು',
      'guide_safety_title': 'ಸಿಂಪರಣೆ ಮಾಡುವಾಗ ಸುರಕ್ಷತೆ',
      'offline_title': 'ಇಂಟರ್ನೆಟ್ ಇಲ್ಲದೆ',
      'offline_explain':
          'ಈ ಆ್ಯಪ್ ಇಂಟರ್ನೆಟ್ ಇಲ್ಲದೆ ಪೂರ್ತಿ ಕೆಲಸ ಮಾಡುತ್ತದೆ. ನಿಮ್ಮ ಫೋಟೋಗಳು ಇದೇ ಫೋನಿನಲ್ಲಿ ಇರುತ್ತವೆ.',
      'offline_stored': 'ಈ ಫೋನಿನಲ್ಲಿರುವ ಫೋಟೋಗಳು',
      'offline_pending': 'ಕಳುಹಿಸಲು ಸಿದ್ಧ',
      'offline_storage_used': 'ಬಳಸಿದ ಜಾಗ',
      'offline_no_upload_yet':
          'ಏಕ್ ಬೂಂದ್ ಸರ್ವರ್‌ಗೆ ಕಳುಹಿಸುವುದು ಇನ್ನೂ ಚಾಲೂ ಆಗಿಲ್ಲ. ಯಾವುದೂ ಈ ಫೋನಿನಿಂದ ಹೊರಗೆ ಹೋಗುವುದಿಲ್ಲ.',
      'offline_open_gallery': 'ನನ್ನ ಫೋಟೋಗಳನ್ನು ನೋಡಿ',
      'scan_title': 'ಫೋಟೋ ತೆಗೆಯಿರಿ',
      'scan_instruction':
          'ಫೋನ್ ಅನ್ನು ಗಿಡದಿಂದ ಸುಮಾರು ಒಂದು ಕೈ ಎತ್ತರದಲ್ಲಿ, ನೇರವಾಗಿ ಕೆಳಗೆ ಹಿಡಿಯಿರಿ. ಗಿಡವನ್ನು ಮಧ್ಯದಲ್ಲಿ ಇಟ್ಟು, ಸುತ್ತಲೂ ಸ್ವಲ್ಪ ಮಣ್ಣು ಕಾಣುವಂತೆ ಮಾಡಿ.',
      'scan_capture': 'ಫೋಟೋ ತೆಗೆಯಿರಿ',
      'scan_pick': 'ಉಳಿಸಿದ ಫೋಟೋ ಆಯ್ಕೆ ಮಾಡಿ',
      'scan_retake': 'ಮತ್ತೆ ತೆಗೆಯಿರಿ',
      'scan_analysing': 'ಫೋಟೋ ನೋಡುತ್ತಿದ್ದೇವೆ...',
      'scan_result_title': 'ನಮ್ಮ ಪ್ರಕಾರ ಇದು',
      'scan_confidence': 'ವಿಶ್ವಾಸ',
      'scan_is_this_right': 'ಇದು ಸರಿಯೇ?',
      'scan_yes_correct': 'ಹೌದು, ಸರಿ',
      'scan_no_wrong': 'ಇಲ್ಲ, ನಾನು ಸರಿಪಡಿಸುತ್ತೇನೆ',
      'scan_pick_label': 'ಸರಿಯಾದ ಹೆಸರು ಆಯ್ಕೆ ಮಾಡಿ',
      'scan_other_label': 'ಬೇರೆ / ನನಗೆ ಗೊತ್ತಿಲ್ಲ',
      'scan_save': 'ಫೋಟೋ ಉಳಿಸಿ',
      'scan_saved': 'ಈ ಫೋನಿನಲ್ಲಿ ಉಳಿಸಲಾಗಿದೆ',
      'scan_no_camera': 'ಈ ಫೋನಿನಲ್ಲಿ ಕ್ಯಾಮೆರಾ ಸಿಗಲಿಲ್ಲ.',
      'scan_permission_denied':
          'ಆ್ಯಪ್‌ಗೆ ಕ್ಯಾಮೆರಾ ಅನುಮತಿ ಬೇಕು. ಸೆಟ್ಟಿಂಗ್ಸ್ ತೆರೆದು ಕ್ಯಾಮೆರಾಗೆ ಅನುಮತಿ ಕೊಡಿ.',
      'scan_model_missing':
          'ಇನ್ನೂ ತರಬೇತಿ ಪಡೆದ ಮಾಡೆಲ್ ಅಳವಡಿಸಿಲ್ಲ, ಹಾಗಾಗಿ ಈ ಹೆಸರು ಕೇವಲ ಮಾದರಿ. ನಿಮ್ಮ ಫೋಟೋ ಆದರೂ ಉಳಿಸಲಾಗಿದೆ ಮತ್ತು ಉಪಯುಕ್ತವಾಗಿದೆ.',
      'gallery_title': 'ನನ್ನ ಫೋಟೋಗಳು',
      'gallery_empty': 'ಇನ್ನೂ ಫೋಟೋ ಇಲ್ಲ. ಫೋಟೋ ತೆಗೆಯಿರಿ ಮೂಲಕ ಸೇರಿಸಿ.',
      'gallery_delete': 'ಅಳಿಸಿ',
      'gallery_delete_confirm': 'ಈ ಫೋಟೋ ಅಳಿಸಬೇಕೇ?',
      'gallery_label': 'ಹೆಸರು',
      'gallery_taken': 'ಯಾವಾಗ ತೆಗೆದದ್ದು',
      'more_title': 'ಇನ್ನಷ್ಟು',
      'more_crop': 'ನನ್ನ ಬೆಳೆ',
      'more_about': 'ಏಕ್ ಬೂಂದ್ ಬಗ್ಗೆ',
      'more_storage': 'ಜಾಗ',
      'more_reset': 'ಆ್ಯಪ್ ರೀಸೆಟ್ ಮಾಡಿ',
      'more_reset_confirm':
          'ಇದು ಈ ಫೋನಿನ ಪ್ರತಿ ಫೋಟೋ ಮತ್ತು ಸೆಟ್ಟಿಂಗ್ ಅನ್ನು ಅಳಿಸುತ್ತದೆ. ಇದು ಮತ್ತೆ ಸಿಗುವುದಿಲ್ಲ.',
      'crop_title': 'ನನ್ನ ಬೆಳೆ',
      'crop_name': 'ಬೆಳೆಯ ಹೆಸರು',
      'crop_sowing_date': 'ಬಿತ್ತನೆ ದಿನಾಂಕ',
      'crop_pick_date': 'ದಿನಾಂಕ ಆಯ್ಕೆ ಮಾಡಿ',
      'crop_save': 'ಉಳಿಸಿ',
      'common_cancel': 'ರದ್ದು',
      'common_delete': 'ಅಳಿಸಿ',
      'common_ok': 'ಸರಿ',
      'common_back': 'ಹಿಂದೆ',
      'common_saved': 'ಉಳಿಸಲಾಗಿದೆ',
      'common_speak': 'ಈ ಪುಟವನ್ನು ಓದಿ ಹೇಳು',
      'common_stop': 'ನಿಲ್ಲಿಸಿ',
      // --- Customer care ---
      'tile_care': 'ಸಹಾಯ',
      'care_title': 'ಗ್ರಾಹಕ ಸಹಾಯ',
      'care_intro':
          'ಏನಾದರೂ ಕೆಲಸ ಮಾಡುತ್ತಿಲ್ಲವೇ, ಅಥವಾ ಅರ್ಥವಾಗುತ್ತಿಲ್ಲವೇ? ಏಕ್ ಬೂಂದ್ ತಂಡದೊಂದಿಗೆ ಮಾತನಾಡಿ.',
      'care_call': 'ನಮಗೆ ಫೋನ್ ಮಾಡಿ',
      'care_whatsapp': 'ವಾಟ್ಸಾಪ್‌ನಲ್ಲಿ ಸಂದೇಶ ಕಳುಹಿಸಿ',
      'care_email': 'ನಮಗೆ ಇಮೇಲ್ ಮಾಡಿ',
      'care_hours': 'ಫೋನ್: ಬೆಳಿಗ್ಗೆ 9 ರಿಂದ ಸಂಜೆ 7 ರವರೆಗೆ, ಸೋಮವಾರದಿಂದ ಶನಿವಾರ',
      'care_copied': 'ಕಾಪಿ ಆಯಿತು',
      'care_copy_hint': 'ಕಾಪಿ ಮಾಡಲು ಒತ್ತಿ ಹಿಡಿಯಿರಿ',
      'care_no_dialer':
          'ಈ ಫೋನಿನಿಂದ ಕರೆ ಮಾಡಲು ಆಗುವುದಿಲ್ಲ. ನಮ್ಮ ನಂಬರ್ ಮೇಲೆ ಬರೆದಿದೆ.',
      'care_no_email': 'ಇಮೇಲ್ ಆ್ಯಪ್ ಸಿಗಲಿಲ್ಲ. ನಮ್ಮ ವಿಳಾಸ ಮೇಲೆ ಬರೆದಿದೆ.',
      'care_no_whatsapp': 'ಈ ಫೋನಿನಲ್ಲಿ ವಾಟ್ಸಾಪ್ ಸಿಗಲಿಲ್ಲ.',
      'care_network_note':
          'ಫೋನ್ ಮತ್ತು ಇಮೇಲ್‌ಗೆ ನೆಟ್‌ವರ್ಕ್ ಬೇಕು. ಆ್ಯಪ್‌ನ ಉಳಿದೆಲ್ಲವೂ ಇಂಟರ್ನೆಟ್ ಇಲ್ಲದೆ ಕೆಲಸ ಮಾಡುತ್ತದೆ.',
      // --- Weedicide advice ---
      'wd_title': 'ಇದು ಸರಿಯಿದ್ದರೆ ಇದನ್ನು ಸಿಂಪರಣೆ ಮಾಡಿ',
      'wd_for_crop': 'ನಿಮ್ಮ ಬೆಳೆಗೆ',
      'wd_product': 'ಕಳೆನಾಶಕ',
      'wd_sold_as': 'ಮಾರುಕಟ್ಟೆಯಲ್ಲಿ ಹೆಸರು',
      'wd_dose_acre': 'ಎಕರೆಗೆ ಪ್ರಮಾಣ',
      'wd_dose_litre': 'ಪ್ರತಿ ಲೀಟರ್ ನೀರಿಗೆ',
      'wd_dose_tank': 'ಒಂದು 15 ಲೀಟರ್ ಟ್ಯಾಂಕ್‌ನಲ್ಲಿ',
      'wd_water': 'ಎಕರೆಗೆ ನೀರು',
      'wd_when': 'ಯಾವಾಗ ಸಿಂಪರಣೆ ಮಾಡಬೇಕು',
      'wd_safety_title': 'ಸಿಂಪರಣೆಗೆ ಮೊದಲು',
      'wd_safety_ppe':
          'ಮಾಸ್ಕ್, ಕೈಗವಸು ಮತ್ತು ಪೂರ್ಣ ತೋಳಿನ ಬಟ್ಟೆ ಹಾಕಿ, ಕಣ್ಣುಗಳನ್ನು ಮುಚ್ಚಿಕೊಳ್ಳಿ.',
      'wd_safety_wind':
          'ಜೋರು ಗಾಳಿಯಲ್ಲಿ, ದಿನದ ಅತಿ ಬಿಸಿಲಿನ ಹೊತ್ತಿನಲ್ಲಿ, ಅಥವಾ ಆರು ಗಂಟೆಯೊಳಗೆ ಮಳೆ ಬರುವ ಸೂಚನೆ ಇದ್ದರೆ ಸಿಂಪರಣೆ ಮಾಡಬೇಡಿ.',
      'wd_safety_label':
          'ಡಬ್ಬದ ಮೇಲಿನ ಲೇಬಲ್ ಓದಿ. ಕೊನೆಯ ಮಾತು ಲೇಬಲ್‌ನದು, ಈ ಆ್ಯಪ್‌ನದಲ್ಲ.',
      'wd_safety_confirm':
          'ಕೊಳ್ಳುವ ಮೊದಲು ಔಷಧ ಮತ್ತು ಪ್ರಮಾಣವನ್ನು ನಿಮ್ಮ ಅಂಗಡಿಯವರಿಂದ ಅಥವಾ ಹತ್ತಿರದ ಕೆವಿಕೆಯಿಂದ ಖಚಿತಪಡಿಸಿಕೊಳ್ಳಿ.',
      'wd_no_crop':
          'ಸ್ಪಷ್ಟ ಉತ್ತರಕ್ಕಾಗಿ ನಿಮ್ಮ ಬೆಳೆಯನ್ನು ಆಯ್ಕೆ ಮಾಡಿ. ಸರಿಯಾದ ಔಷಧ ನೀವು ಏನು ಬಿತ್ತಿದ್ದೀರಿ ಎಂಬುದರ ಮೇಲೆ ನಿಂತಿದೆ, ತಪ್ಪು ಔಷಧ ಬೆಳೆಯನ್ನೇ ಸಾಯಿಸಬಹುದು - ಅಲ್ಲಿಯವರೆಗೆ ಕೆಳಗೆ ಪ್ರತಿ ಬೆಳೆ ಕೊಟ್ಟಿದೆ.',
      'wd_set_crop': 'ನನ್ನ ಬೆಳೆ ಆಯ್ಕೆ ಮಾಡಿ',
      'wd_unknown_crop':
          'ನಿಮ್ಮ ಬೆಳೆ ಇನ್ನೂ ನಮ್ಮ ಪಟ್ಟಿಯಲ್ಲಿ ಇಲ್ಲ. ಕೆಳಗೆ ಪರಿಶೀಲಿಸಿದ ಪ್ರತಿ ಬೆಳೆಗೂ ಔಷಧ ಕೊಟ್ಟಿದೆ - ನಿಮ್ಮ ಬೆಳೆಗೆ ಹತ್ತಿರವಾದದ್ದನ್ನು ಆಯ್ಕೆ ಮಾಡಿ.',
      'wd_none_for_weed': 'ಈ ಕಳೆಗೆ ನಮ್ಮಲ್ಲಿ ಇನ್ನೂ ಪರಿಶೀಲಿಸಿದ ಔಷಧ ಇಲ್ಲ.',
      'wd_mix_metsulfuron':
          'ಒಂದು ಟ್ಯಾಂಕ್‌ಗೆ ಈ ಪ್ರಮಾಣ ತೂಕ ಮಾಡಲು ತೀರಾ ಕಡಿಮೆ. ಪೂರ್ತಿ 8 ಗ್ರಾಂ ಪ್ಯಾಕೆಟ್ ಅನ್ನು 1 ಲೀಟರ್ ನೀರಿನಲ್ಲಿ ಕರಗಿಸಿ, ನಂತರ ಆ ಮಿಶ್ರಣದ 75 ಮಿಲಿಲೀಟರ್ ಅನ್ನು ಪ್ರತಿ 15 ಲೀಟರ್ ಟ್ಯಾಂಕ್‌ಗೆ ಹಾಕಿ.',
      'wd_timing_soybean':
          'ಮೊಳಕೆ ಬಂದ ಕೂಡಲೇ, ಬಿತ್ತನೆಯ 15 ರಿಂದ 20 ದಿನಗಳ ನಂತರ, ಕಳೆಗೆ 2 ರಿಂದ 4 ಎಲೆ ಇದ್ದಾಗ.',
      'wd_timing_groundnut':
          'ಮೊಳಕೆ ಬಂದ ಕೂಡಲೇ, ಬಿತ್ತನೆಯ 15 ರಿಂದ 20 ದಿನಗಳ ನಂತರ, ಕಳೆಗೆ 2 ರಿಂದ 4 ಎಲೆ ಇದ್ದಾಗ.',
      'wd_timing_pulses':
          'ಮೊಳಕೆ ಬಂದ ಕೂಡಲೇ, ಬಿತ್ತನೆಯ 15 ರಿಂದ 20 ದಿನಗಳ ನಂತರ, ಕಳೆಗೆ 2 ರಿಂದ 4 ಎಲೆ ಇದ್ದಾಗ.',
      'wd_timing_wheat':
          'ಬಿತ್ತನೆಯ 25 ರಿಂದ 35 ದಿನಗಳ ನಂತರ, ಕಳೆಗೆ 3 ರಿಂದ 4 ಎಲೆ ಇದ್ದಾಗ, ಮೊದಲ ನೀರಿನ ನಂತರ.',
      'crop_soybean': 'ಸೋಯಾಬೀನ್',
      'crop_groundnut': 'ಕಡಲೆಕಾಯಿ',
      'crop_pulses': 'ಉದ್ದು, ಹೆಸರು ಅಥವಾ ತೊಗರಿ',
      'crop_wheat': 'ಗೋಧಿ',
    },
  };

  /// Looks up [key] for [languageCode], falling back to English and then to
  /// the key itself, so a missing translation degrades to readable text
  /// instead of crashing in a farmer's hand.
  static String of(String languageCode, String key) {
    return _values[languageCode]?[key] ?? _values['en']?[key] ?? key;
  }

  /// All keys present in English - used by the test that checks no language
  /// has drifted out of sync.
  static Iterable<String> get englishKeys => _values['en']!.keys;

  static Map<String, String> table(String languageCode) =>
      _values[languageCode] ?? _values['en']!;
}
