import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/scan_storage_service.dart';
import '../services/settings_service.dart';
import '../services/weed_detector.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';
import 'crop_screen.dart';
import 'gallery_screen.dart';

/// Settings and the destructive reset, behind the "..." tile.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final ScanStorageService storage = context.watch<ScanStorageService>();
    final WeedDetector detector = context.read<WeedDetector>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('more_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t('more_title'),
              settings.t('more_crop'),
              settings.t('gallery_title'),
              settings.t('more_about'),
            ].join('. '),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          _Row(
            icon: Icons.grass_outlined,
            label: settings.t('more_crop'),
            subtitle: settings.cropName,
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext _) => const CropScreen(),
              ),
            ),
          ),
          _Row(
            icon: Icons.photo_library_outlined,
            label: settings.t('gallery_title'),
            subtitle: '${storage.count}',
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext _) => const GalleryScreen(),
              ),
            ),
          ),
          const SizedBox(height: 18),
          AppCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    settings.t('more_about'),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Ek Boond is a precision weed sprayer that treats only '
                    'the weeds instead of the whole field. This app is its '
                    'companion: it explains the module, works without '
                    'internet, and collects labelled weed photos that make '
                    'the detector better over time.',
                    style: TextStyle(fontSize: 15, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  const _KeyValue(label: 'App version', value: '0.1.0'),
                  _KeyValue(label: 'Detector', value: detector.version),
                  _KeyValue(
                    label: 'Trained model installed',
                    value: detector.isRealModel ? 'yes' : 'no (placeholder)',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 26),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger, width: 2),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 26),
            label: Text(settings.t('more_reset')),
            onPressed: () async {
              final bool confirmed = await showDialog<bool>(
                    context: context,
                    builder: (BuildContext dialogContext) => AlertDialog(
                      title: Text(settings.t('more_reset')),
                      content: Text(
                        settings.t('more_reset_confirm'),
                        style: const TextStyle(fontSize: 16, height: 1.4),
                      ),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: Text(settings.t('common_cancel')),
                        ),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: Text(
                            settings.t('common_delete'),
                            style: const TextStyle(color: AppColors.danger),
                          ),
                        ),
                      ],
                    ),
                  ) ??
                  false;
              if (!confirmed) return;

              // Photos first: if this half-fails, settings still describe a
              // real state. Clearing settings first would leave orphaned
              // photos with no language set.
              await storage.deleteAll();
              await settings.resetSettings();
              if (!context.mounted) return;
              Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
            },
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          leading: Icon(icon, size: 32, color: AppColors.darkGreen),
          title: Text(
            label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.inkSoft,
                  ),
                ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 30),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 14, color: AppColors.inkSoft),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
