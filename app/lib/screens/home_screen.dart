import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/home_tile.dart';
import '../widgets/speak_button.dart';
import 'crop_screen.dart';
import 'customer_care_screen.dart';
import 'guide_screen.dart';
import 'language_screen.dart';
import 'more_screen.dart';
import 'offline_screen.dart';
import 'scan_screen.dart';

/// The grid of big buttons the farmer sees on opening the app.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    final List<Widget> tiles = <Widget>[
      HomeTile(
        icon: Icons.translate_rounded,
        label: settings.t('tile_language'),
        onTap: () => _open(context, const LanguageScreen()),
      ),
      HomeTile(
        icon: Icons.info_outline_rounded,
        label: settings.t('tile_info'),
        onTap: () => _open(context, const GuideScreen()),
      ),
      HomeTile(
        icon: Icons.cloud_off_rounded,
        label: settings.t('tile_offline'),
        onTap: () => _open(context, const OfflineScreen()),
      ),
      HomeTile(
        icon: Icons.center_focus_strong_rounded,
        label: settings.t('tile_scan'),
        highlighted: true,
        onTap: () => _open(context, const ScanScreen()),
      ),
      HomeTile(
        icon: Icons.support_agent_rounded,
        label: settings.t('tile_care'),
        onTap: () => _open(context, const CustomerCareScreen()),
      ),
      HomeTile(
        icon: Icons.more_horiz_rounded,
        label: settings.t('tile_more'),
        onTap: () => _open(context, const MoreScreen()),
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(
                children: <Widget>[
                  const Expanded(child: _Wordmark()),
                  SpeakButton(
                    textBuilder: () => <String>[
                      settings.t('app_name'),
                      settings.t('home_subtitle'),
                      settings.t('tile_language'),
                      settings.t('tile_info'),
                      settings.t('tile_offline'),
                      settings.t('tile_scan'),
                      settings.t('tile_care'),
                      settings.t('tile_more'),
                    ].join('. '),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
              child: Text(
                settings.t('home_subtitle'),
                style: const TextStyle(
                  color: AppColors.inkSoft,
                  fontSize: 15,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                // A fixed 2-column grid keeps the tiles thumb-sized on
                // everything from a 5" budget phone to a tablet.
                //
                // Six tiles means three rows, so the aspect ratio is wider
                // than the square it used to be - at 0.92 the third row
                // fell off the bottom of a 5" screen. The grid still
                // scrolls if a large system font pushes it over.
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 1.12,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: tiles,
                ),
              ),
            ),
            const _CropStatusStrip(),
          ],
        ),
      ),
    );
  }

  static void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (BuildContext _) => screen),
    );
  }
}

/// "EK" in deep green, "BOOND" in leaf green and letter-spaced, matching the
/// product branding.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: const TextSpan(
        children: <TextSpan>[
          TextSpan(
            text: 'EK',
            style: TextStyle(
              color: AppColors.darkGreen,
              fontSize: 38,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
            ),
          ),
          TextSpan(
            text: ' BOOND',
            style: TextStyle(
              color: AppColors.leafGreen,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: 6,
            ),
          ),
        ],
      ),
    );
  }
}

/// The one-line crop summary pinned under the grid: "Wheat - sown 12 Nov -
/// day 52". Tapping it opens the crop editor.
class _CropStatusStrip extends StatelessWidget {
  const _CropStatusStrip();

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final String? crop = settings.cropName;
    final DateTime? sown = settings.sowingDate;
    final int? day = settings.daysSinceSowing;

    final String text;
    if (crop == null) {
      text = settings.t('crop_status_none');
    } else if (sown == null || day == null) {
      text = crop;
    } else {
      final String sownOn = DateFormat('d MMM').format(sown);
      text = '$crop  ·  ${settings.t('crop_sown')} $sownOn  ·  '
          '${settings.t('crop_day')} $day';
    }

    return InkWell(
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (BuildContext _) => const CropScreen()),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  color: crop == null ? AppColors.inkSoft : AppColors.ink,
                  fontWeight: crop == null ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.edit_outlined,
                size: 22, color: AppColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
