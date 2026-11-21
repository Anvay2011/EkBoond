import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:provider/provider.dart';

import '../l10n/guide_content.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';

/// List of guide topics; tapping one opens its steps and video slot.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const Map<String, IconData> _icons = <String, IconData>{
    'backpack': Icons.backpack_outlined,
    'water_drop': Icons.water_drop_outlined,
    'tune': Icons.tune_rounded,
    'battery_charging_full': Icons.battery_charging_full_rounded,
    'health_and_safety': Icons.health_and_safety_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('guide_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t('guide_title'),
              settings.t('guide_intro'),
              ...GuideTopic.all.map((GuideTopic t) => settings.t(t.titleKey)),
            ].join('. '),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 18),
            child: Text(
              settings.t('guide_intro'),
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.inkSoft,
                height: 1.35,
              ),
            ),
          ),
          ...GuideTopic.all.map((GuideTopic topic) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  leading: Icon(
                    _icons[topic.icon] ?? Icons.menu_book_outlined,
                    size: 36,
                    color: AppColors.darkGreen,
                  ),
                  title: Text(
                    settings.t(topic.titleKey),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 30),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (BuildContext _) =>
                          GuideDetailScreen(topic: topic),
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// One topic: video slot on top, numbered steps underneath.
class GuideDetailScreen extends StatelessWidget {
  const GuideDetailScreen({super.key, required this.topic});

  final GuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final List<String> steps = topic.stepsFor(settings.languageCode);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          settings.t(topic.titleKey),
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t(topic.titleKey),
              ...steps.asMap().entries.map(
                    (MapEntry<int, String> e) => '${e.key + 1}. ${e.value}',
                  ),
            ].join('. '),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: <Widget>[
          _VideoSlot(assetPath: topic.videoAsset),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              settings.t('guide_steps'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.darkGreen,
              ),
            ),
          ),
          ...steps.asMap().entries.map(
                (MapEntry<int, String> entry) => _StepRow(
                  number: entry.key + 1,
                  text: entry.value,
                ),
              ),
        ],
      ),
    );
  }
}

/// Where a guide video will be shown once one exists.
///
/// No video files are bundled yet, so rather than shipping a broken player
/// this checks whether the asset is actually present and says plainly that
/// the video is missing. When the real .mp4 files are added to
/// assets/videos/ and listed in pubspec.yaml, replace the placeholder branch
/// with a `video_player` widget - the asset path is already wired through
/// from GuideTopic.videoAsset.
class _VideoSlot extends StatelessWidget {
  const _VideoSlot({required this.assetPath});

  final String assetPath;

  Future<bool> _assetExists() async {
    try {
      await rootBundle.load(assetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return FutureBuilder<bool>(
      future: _assetExists(),
      builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
        final bool present = snapshot.data ?? false;

        return AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.tile,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.tileBorder),
            ),
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    present
                        ? Icons.play_circle_outline_rounded
                        : Icons.videocam_off_outlined,
                    size: 52,
                    color: AppColors.leafGreen,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    present
                        ? assetPath.split('/').last
                        : settings.t('guide_video_placeholder'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: Text(
                      present
                          ? 'Add a video_player widget here to play it.'
                          : settings.t('guide_video_placeholder_body'),
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.darkGreen,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text,
                style: const TextStyle(fontSize: 17, height: 1.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
