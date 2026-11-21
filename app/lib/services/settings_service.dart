import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';

/// App-wide preferences: language, read-aloud, and the farmer's current crop.
///
/// Everything lives in SharedPreferences, so it survives a restart and needs
/// no network. Listeners rebuild the whole app when the language changes.
class SettingsService extends ChangeNotifier {
  SettingsService._(this._prefs) {
    _languageCode = _prefs.getString(_kLanguage) ?? 'en';
    _readAloud = _prefs.getBool(_kReadAloud) ?? false;
    _cropName = _prefs.getString(_kCropName);
    final String? sown = _prefs.getString(_kSowingDate);
    _sowingDate = sown == null ? null : DateTime.tryParse(sown);
  }

  static const String _kLanguage = 'language_code';
  static const String _kReadAloud = 'read_aloud';
  static const String _kCropName = 'crop_name';
  static const String _kSowingDate = 'crop_sowing_date';

  final SharedPreferences _prefs;

  late String _languageCode;
  late bool _readAloud;
  String? _cropName;
  DateTime? _sowingDate;

  static Future<SettingsService> create() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return SettingsService._(prefs);
  }

  String get languageCode => _languageCode;
  AppLanguage get language => AppLanguage.byCode(_languageCode);
  bool get readAloud => _readAloud;
  String? get cropName => _cropName;
  DateTime? get sowingDate => _sowingDate;

  /// Days since sowing, inclusive of the sowing day (day 1 = sowing day).
  /// Null when no crop is set. Computed from date-only values so a capture at
  /// 23:00 and one at 01:00 the next morning do not land on the same day.
  int? get daysSinceSowing {
    final DateTime? sown = _sowingDate;
    if (sown == null) return null;
    final DateTime now = DateTime.now();
    final DateTime a = DateTime(sown.year, sown.month, sown.day);
    final DateTime b = DateTime(now.year, now.month, now.day);
    return b.difference(a).inDays + 1;
  }

  /// Shorthand so widgets can write `settings.t('scan_title')`.
  String t(String key) => AppStrings.of(_languageCode, key);

  Future<void> setLanguage(String code) async {
    if (_languageCode == code) return;
    _languageCode = code;
    await _prefs.setString(_kLanguage, code);
    notifyListeners();
  }

  Future<void> setReadAloud(bool value) async {
    if (_readAloud == value) return;
    _readAloud = value;
    await _prefs.setBool(_kReadAloud, value);
    notifyListeners();
  }

  Future<void> setCrop({required String? name, required DateTime? sownOn}) async {
    _cropName = (name == null || name.trim().isEmpty) ? null : name.trim();
    _sowingDate = sownOn;

    if (_cropName == null) {
      await _prefs.remove(_kCropName);
    } else {
      await _prefs.setString(_kCropName, _cropName!);
    }
    if (sownOn == null) {
      await _prefs.remove(_kSowingDate);
    } else {
      await _prefs.setString(_kSowingDate, sownOn.toIso8601String());
    }
    notifyListeners();
  }

  /// Wipes every preference. Photos are removed separately by
  /// `ScanStorageService.deleteAll` - this only clears settings.
  Future<void> resetSettings() async {
    await _prefs.clear();
    _languageCode = 'en';
    _readAloud = false;
    _cropName = null;
    _sowingDate = null;
    notifyListeners();
  }
}
