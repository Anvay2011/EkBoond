import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/scan_storage_service.dart';
import 'services/settings_service.dart';
import 'services/speech_service.dart';
import 'services/weed_detector.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Portrait only: the app is used one-handed, outdoors, often with the
  // other hand on a spray lance. A rotating camera preview is a liability.
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);

  // Both services read from disk, so they are built before the first frame
  // rather than loading in behind a spinner. This is the only async work on
  // startup and it is small - a prefs read and a JSON index.
  final SettingsService settings = await SettingsService.create();
  final ScanStorageService storage = await ScanStorageService.create();

  final WeedDetector detector = await _loadDetector();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<ScanStorageService>.value(value: storage),
        ChangeNotifierProvider<SpeechService>(
          create: (_) => SpeechService(),
        ),
        Provider<WeedDetector>.value(value: detector),
      ],
      child: const EkBoondApp(),
    ),
  );
}

/// Loads the trained model if one is bundled, and falls back to the
/// placeholder if not.
///
/// The fallback is deliberate rather than a crash: a build without
/// assets/models/weed_model.tflite is still a completely useful app - the
/// farmer can still photograph and label weeds, which is how the training
/// data gets collected in the first place. The Scan screen reads
/// `isRealModel` and tells them plainly which one is running, and every
/// saved record stores `modelVersion`, so placeholder-era photos stay
/// distinguishable from real-model ones when you retrain.
Future<WeedDetector> _loadDetector() async {
  final WeedDetector real = TfliteWeedDetector();
  try {
    await real.load();
    return real;
  } catch (e) {
    // Missing asset, a label list that has drifted from WeedSpecies, or a
    // model the device cannot run. None of these should stop the app.
    debugPrint('No trained model loaded ($e) - using the placeholder.');
    await real.dispose();
    final WeedDetector placeholder = PlaceholderWeedDetector();
    await placeholder.load();
    return placeholder;
  }
}

class EkBoondApp extends StatelessWidget {
  const EkBoondApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ek Boond',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Text scaling is clamped, not disabled: a farmer who has set a large
      // system font still gets larger text, but not so large that the home
      // grid stops fitting on screen.
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: 1.3,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeScreen(),
    );
  }
}
