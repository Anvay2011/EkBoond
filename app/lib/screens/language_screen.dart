import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/settings_service.dart';
import '../services/speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';

/// Language picker plus the read-aloud switch.
///
/// Each language is written in its own script at a large size: a farmer who
/// cannot read English must still be able to find their own language on this
/// screen without help. Tapping a language also speaks its name, so the
/// screen is navigable by ear alone once read-aloud is on.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('language_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () =>
                '${settings.t('language_title')}. ${settings.t('language_hint')}',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              settings.t('language_hint'),
              style: const TextStyle(fontSize: 16, color: AppColors.inkSoft),
            ),
          ),
          const SizedBox(height: 16),
          ...AppLanguage.supported.map(
            (AppLanguage language) => _LanguageRow(language: language),
          ),
          const SizedBox(height: 28),
          AppCard(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: settings.readAloud,
                    title: Text(
                      settings.t('language_readaloud'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    secondary: const Icon(
                      Icons.record_voice_over_outlined,
                      size: 30,
                      color: AppColors.darkGreen,
                    ),
                    onChanged: (bool value) async {
                      await settings.setReadAloud(value);
                      if (!value) {
                        if (!context.mounted) return;
                        await context.read<SpeechService>().stop();
                      }
                    },
                  ),
                  Text(
                    settings.t('language_readaloud_hint'),
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.inkSoft,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.language});

  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final bool selected = settings.languageCode == language.code;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: selected ? AppColors.darkGreen : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            await settings.setLanguage(language.code);
            if (!context.mounted) return;

            // Speak the confirmation in the language just chosen - the most
            // direct way to tell a non-reading user the tap worked.
            if (settings.readAloud) {
              await context.read<SpeechService>().speak(
                    AppStrings.of(language.code, 'language_saved'),
                    ttsLocale: language.ttsLocale,
                  );
            }
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? AppColors.darkGreen : const Color(0xFFE2E2DA),
                width: 2,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        language.nativeName,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : AppColors.ink,
                        ),
                      ),
                      if (language.nativeName != language.englishName)
                        Text(
                          language.englishName,
                          style: TextStyle(
                            fontSize: 15,
                            color: selected
                                ? Colors.white70
                                : AppColors.inkSoft,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  size: 32,
                  color: selected ? AppColors.leafGreen : AppColors.inkSoft,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
