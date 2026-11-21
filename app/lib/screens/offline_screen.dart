import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/scan_storage_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';
import 'gallery_screen.dart';

/// What the app is holding, and where it is.
///
/// The cloud-with-a-slash button promises "this works without internet", and
/// this screen has to make that promise checkable: how many photos, how much
/// space, and an explicit statement that nothing has been sent anywhere.
/// Saying "0 uploaded" would imply uploading exists; it does not yet, and
/// the screen says so.
class OfflineScreen extends StatelessWidget {
  const OfflineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final ScanStorageService storage = context.watch<ScanStorageService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('offline_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t('offline_title'),
              settings.t('offline_explain'),
              '${settings.t('offline_stored')}: ${storage.count}',
              settings.t('offline_no_upload_yet'),
            ].join('. '),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              color: AppColors.tile,
              borderRadius: BorderRadius.circular(22),
            ),
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.cloud_off_rounded,
                    size: 40, color: AppColors.leafGreen),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    settings.t('offline_explain'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _StatTile(
            icon: Icons.photo_camera_back_outlined,
            label: settings.t('offline_stored'),
            value: '${storage.count}',
          ),
          const SizedBox(height: 10),
          _StatTile(
            icon: Icons.upload_outlined,
            label: settings.t('offline_pending'),
            value: '${storage.pendingUpload}',
          ),
          const SizedBox(height: 10),
          FutureBuilder<int>(
            future: storage.storageUsedBytes(),
            builder: (BuildContext context, AsyncSnapshot<int> snapshot) {
              return _StatTile(
                icon: Icons.sd_storage_outlined,
                label: settings.t('offline_storage_used'),
                value: snapshot.hasData
                    ? _formatBytes(snapshot.data!)
                    : '...',
              );
            },
          ),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4DF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.warning),
            ),
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.lock_outline_rounded,
                    size: 24, color: AppColors.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    settings.t('offline_no_upload_yet'),
                    style: const TextStyle(fontSize: 15, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.photo_library_outlined, size: 26),
            label: Text(settings.t('offline_open_gallery')),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext _) => const GalleryScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 30, color: AppColors.darkGreen),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 17, height: 1.3),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.darkGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
