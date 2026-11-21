import 'package:flutter/foundation.dart';

/// One labelled photo captured by a farmer.
///
/// This is the unit of training data the whole app exists to collect, so it
/// is deliberately conservative: everything needed to retrain from it later
/// is stored, and nothing that could identify the farmer is.
@immutable
class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.imageFileName,
    required this.capturedAt,
    required this.labelId,
    required this.predictedLabelId,
    required this.predictedConfidence,
    required this.farmerConfirmed,
    required this.modelVersion,
    this.cropName,
    this.uploaded = false,
  });

  /// Unique id, also used as the image file name stem.
  final String id;

  /// File name (not full path) inside the app's `scans/` directory.
  ///
  /// Only the name is stored: on Android the application-documents path
  /// changes between installs and OS upgrades, so a persisted absolute path
  /// would silently break. The full path is rebuilt at read time.
  final String imageFileName;

  final DateTime capturedAt;

  /// What the record is labelled as - the farmer's answer wins over the
  /// model's guess.
  final String labelId;

  /// What the model guessed, kept even after a correction. The
  /// model-was-wrong cases are the most valuable rows in the dataset.
  final String predictedLabelId;

  /// 0.0 - 1.0.
  final double predictedConfidence;

  /// True when the farmer tapped "yes, correct"; false when they corrected it.
  final bool farmerConfirmed;

  /// Which detector produced the prediction, e.g. "placeholder-v0" or
  /// "yolo11n-mhweed16-v1". Without this a mixed dataset is unusable.
  final String modelVersion;

  /// Crop the farmer had set at capture time, if any. Useful context for
  /// training (the same weed looks different in soybean vs wheat).
  final String? cropName;

  /// Reserved for the future server sync. Always false today.
  final bool uploaded;

  ScanRecord copyWith({String? labelId, bool? uploaded}) {
    return ScanRecord(
      id: id,
      imageFileName: imageFileName,
      capturedAt: capturedAt,
      labelId: labelId ?? this.labelId,
      predictedLabelId: predictedLabelId,
      predictedConfidence: predictedConfidence,
      farmerConfirmed: farmerConfirmed,
      modelVersion: modelVersion,
      cropName: cropName,
      uploaded: uploaded ?? this.uploaded,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'imageFileName': imageFileName,
        'capturedAt': capturedAt.toIso8601String(),
        'labelId': labelId,
        'predictedLabelId': predictedLabelId,
        'predictedConfidence': predictedConfidence,
        'farmerConfirmed': farmerConfirmed,
        'modelVersion': modelVersion,
        'cropName': cropName,
        'uploaded': uploaded,
      };

  /// Tolerant parser. A record written by an older build must still load -
  /// losing a farmer's photo because a field was added is unacceptable.
  static ScanRecord? tryFromJson(Map<String, dynamic> json) {
    final Object? id = json['id'];
    final Object? fileName = json['imageFileName'];
    final Object? capturedAt = json['capturedAt'];
    if (id is! String || fileName is! String || capturedAt is! String) {
      return null;
    }
    final DateTime? parsedDate = DateTime.tryParse(capturedAt);
    if (parsedDate == null) return null;

    return ScanRecord(
      id: id,
      imageFileName: fileName,
      capturedAt: parsedDate,
      labelId: json['labelId'] as String? ?? 'unknown',
      predictedLabelId: json['predictedLabelId'] as String? ?? 'unknown',
      predictedConfidence:
          (json['predictedConfidence'] as num?)?.toDouble() ?? 0.0,
      farmerConfirmed: json['farmerConfirmed'] as bool? ?? false,
      modelVersion: json['modelVersion'] as String? ?? 'unknown',
      cropName: json['cropName'] as String?,
      uploaded: json['uploaded'] as bool? ?? false,
    );
  }
}
