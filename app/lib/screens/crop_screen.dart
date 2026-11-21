import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/speak_button.dart';

/// Crop name and sowing date, which feed the status strip on the home screen
/// and get attached to every captured photo as training context.
class CropScreen extends StatefulWidget {
  const CropScreen({super.key});

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late final TextEditingController _nameController;
  DateTime? _sowingDate;

  @override
  void initState() {
    super.initState();
    final SettingsService settings = context.read<SettingsService>();
    _nameController = TextEditingController(text: settings.cropName ?? '');
    _sowingDate = settings.sowingDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _sowingDate ?? now,
      // A sowing date more than two years back is almost certainly a
      // mis-tap, and a future date is impossible.
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) setState(() => _sowingDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('crop_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t('crop_title'),
              settings.t('crop_name'),
              settings.t('crop_sowing_date'),
            ].join('. '),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          Text(
            settings.t('crop_name'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(
              hintText: 'Wheat',
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            settings.t('crop_sowing_date'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_month_rounded, size: 26),
            label: Text(
              _sowingDate == null
                  ? settings.t('crop_pick_date')
                  : DateFormat('d MMMM yyyy').format(_sowingDate!),
            ),
          ),
          if (_sowingDate != null) ...<Widget>[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _sowingDate = null),
                icon: const Icon(Icons.clear_rounded, size: 20),
                label: Text(settings.t('common_cancel')),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                ),
              ),
            ),
          ],
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () async {
              await settings.setCrop(
                name: _nameController.text,
                sownOn: _sowingDate,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(settings.t('common_saved'))),
              );
              Navigator.of(context).pop();
            },
            child: Text(settings.t('crop_save')),
          ),
        ],
      ),
    );
  }
}
