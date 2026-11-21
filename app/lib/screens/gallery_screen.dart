import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/scan_record.dart';
import '../models/weed_species.dart';
import '../services/scan_storage_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';

/// Everything the farmer has captured, newest first.
///
/// This is also the honest answer to "where did my photo go?" - the app
/// claims the photo is kept on the phone, and this screen is the proof.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final ScanStorageService storage = context.watch<ScanStorageService>();
    final List<ScanRecord> records = storage.records;

    return Scaffold(
      appBar: AppBar(
        title: Text('${settings.t('gallery_title')} (${records.length})'),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => records.isEmpty
                ? settings.t('gallery_empty')
                : '${settings.t('gallery_title')}: ${records.length}',
          ),
        ],
      ),
      body: records.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.photo_library_outlined,
                        size: 64, color: AppColors.inkSoft),
                    const SizedBox(height: 18),
                    Text(
                      settings.t('gallery_empty'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, height: 1.4),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
              itemCount: records.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                return _RecordCard(record: records[index]);
              },
            ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.record});

  final ScanRecord record;

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final ScanStorageService storage = context.read<ScanStorageService>();
    final WeedSpecies species = WeedSpecies.byId(record.labelId);
    final File image = storage.imageFileFor(record);

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 84,
                height: 84,
                // The file can be missing if storage was cleared from the
                // Android settings app while the index survived. Degrade to
                // a placeholder rather than throwing inside a list.
                child: Image.file(
                  image,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: const Color(0xFFE2E2DA),
                    child: const Icon(Icons.broken_image_outlined,
                        color: AppColors.inkSoft),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    species.displayName(settings.languageCode),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('d MMM yyyy, h:mm a').format(record.capturedAt),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      _Chip(
                        text: record.farmerConfirmed
                            ? 'model agreed'
                            : 'farmer corrected',
                        highlight: !record.farmerConfirmed,
                      ),
                      _Chip(text: record.modelVersion),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: settings.t('gallery_delete'),
              icon: const Icon(Icons.delete_outline_rounded,
                  size: 26, color: AppColors.danger),
              onPressed: () async {
                final bool confirmed = await showDialog<bool>(
                      context: context,
                      builder: (BuildContext dialogContext) => AlertDialog(
                        content: Text(
                          settings.t('gallery_delete_confirm'),
                          style: const TextStyle(fontSize: 17),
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
                if (confirmed) await storage.delete(record.id);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFFFF4DF) : const Color(0xFFEDEDE6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlight ? AppColors.warning : const Color(0xFFDADAD2),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
      ),
    );
  }
}
