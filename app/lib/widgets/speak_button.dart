import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/settings_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';

/// The speaker icon that reads a page aloud.
///
/// Lives in the app bar of every screen that has text worth hearing. It is
/// hidden entirely when read-aloud is switched off, so the chrome stays
/// quiet for farmers who do not need it.
///
/// [textBuilder] is a callback rather than a String so the page's text is
/// assembled only when the button is actually pressed - no cost on every
/// rebuild.
class SpeakButton extends StatelessWidget {
  const SpeakButton({super.key, required this.textBuilder});

  final String Function() textBuilder;

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    if (!settings.readAloud) return const SizedBox.shrink();

    final SpeechService speech = context.watch<SpeechService>();
    final bool speaking = speech.speaking;

    return IconButton(
      tooltip: speaking ? settings.t('common_stop') : settings.t('common_speak'),
      iconSize: 32,
      icon: Icon(
        speaking ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
        color: speaking ? AppColors.danger : AppColors.darkGreen,
      ),
      onPressed: () async {
        if (speaking) {
          await speech.stop();
          return;
        }
        await speech.speak(
          textBuilder(),
          ttsLocale: settings.language.ttsLocale,
        );
        if (!context.mounted) return;
        if (!speech.lastLanguageAvailable) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'The ${settings.language.englishName} voice is not installed '
                'on this phone. Install it from Settings > Language & input > '
                'Text-to-speech.',
              ),
              duration: const Duration(seconds: 6),
            ),
          );
        }
      },
    );
  }
}
