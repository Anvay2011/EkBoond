import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/scan_record.dart';

/// Local-only store for captured photos and their labels.
///
/// Deliberately plain files rather than a database: the whole point is that
/// the dataset can be pulled off a phone, or recovered from a broken app,
/// with nothing more than a file browser. `index.json` plus a folder of
/// JPEGs is readable by anyone, forever.
///
/// Nothing in this class touches the network. Upload is a later feature; the
/// `uploaded` flag and `pendingUpload` getter are the hooks for it.
class ScanStorageService extends ChangeNotifier {
  ScanStorageService._(this._scansDir, this._indexFile, this._records);

  static const String _indexFileName = 'index.json';
  static const String _scansDirName = 'scans';

  final Directory _scansDir;
  final File _indexFile;
  List<ScanRecord> _records;

  /// Newest first - the order the gallery wants.
  List<ScanRecord> get records => List<ScanRecord>.unmodifiable(_records);

  int get count => _records.length;

  int get pendingUpload =>
      _records.where((ScanRecord r) => !r.uploaded).length;

  Directory get scansDirectory => _scansDir;

  static Future<ScanStorageService> create() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory scansDir = Directory('${docs.path}/$_scansDirName');
    if (!await scansDir.exists()) {
      await scansDir.create(recursive: true);
    }
    final File indexFile = File('${scansDir.path}/$_indexFileName');

    final List<ScanRecord> loaded = await _readIndex(indexFile);
    return ScanStorageService._(scansDir, indexFile, loaded);
  }

  static Future<List<ScanRecord>> _readIndex(File indexFile) async {
    if (!await indexFile.exists()) return <ScanRecord>[];
    try {
      final String raw = await indexFile.readAsString();
      if (raw.trim().isEmpty) return <ScanRecord>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <ScanRecord>[];

      final List<ScanRecord> out = <ScanRecord>[];
      for (final Object? entry in decoded) {
        if (entry is! Map) continue;
        final ScanRecord? record =
            ScanRecord.tryFromJson(Map<String, dynamic>.from(entry));
        if (record != null) out.add(record);
      }
      out.sort((ScanRecord a, ScanRecord b) =>
          b.capturedAt.compareTo(a.capturedAt));
      return out;
    } catch (e) {
      // A corrupt index must not take the photos down with it. The JPEGs are
      // still on disk and can be recovered by hand.
      debugPrint('ScanStorageService: could not read index ($e)');
      return <ScanRecord>[];
    }
  }

  /// Rebuilds the full path for a record. Paths are never persisted - see
  /// `ScanRecord.imageFileName` for why.
  File imageFileFor(ScanRecord record) =>
      File('${_scansDir.path}/${record.imageFileName}');

  /// Moves [sourceImage] into the store and records its label.
  ///
  /// The image is written before the index is, so a crash in between leaves
  /// an orphan JPEG (harmless, recoverable) rather than an index row pointing
  /// at a file that does not exist (a broken gallery).
  Future<ScanRecord> add({
    required File sourceImage,
    required String labelId,
    required String predictedLabelId,
    required double predictedConfidence,
    required bool farmerConfirmed,
    required String modelVersion,
    String? cropName,
  }) async {
    final DateTime now = DateTime.now();
    final String id = '${now.millisecondsSinceEpoch}_'
        '${now.microsecond.toString().padLeft(6, '0')}';
    final String fileName = '$id.jpg';
    final File destination = File('${_scansDir.path}/$fileName');

    await sourceImage.copy(destination.path);
    // The camera plugin writes to a cache directory; clean up so the phone
    // does not accumulate two copies of every photo.
    try {
      if (await sourceImage.exists()) await sourceImage.delete();
    } catch (_) {
      // Non-fatal: a stale cache file is not worth failing a save over.
    }

    final ScanRecord record = ScanRecord(
      id: id,
      imageFileName: fileName,
      capturedAt: now,
      labelId: labelId,
      predictedLabelId: predictedLabelId,
      predictedConfidence: predictedConfidence,
      farmerConfirmed: farmerConfirmed,
      modelVersion: modelVersion,
      cropName: cropName,
    );

    _records = <ScanRecord>[record, ..._records];
    await _writeIndex();
    notifyListeners();
    return record;
  }

  Future<void> updateLabel(String recordId, String newLabelId) async {
    final int index = _records.indexWhere((ScanRecord r) => r.id == recordId);
    if (index < 0) return;
    _records = List<ScanRecord>.from(_records)
      ..[index] = _records[index].copyWith(labelId: newLabelId);
    await _writeIndex();
    notifyListeners();
  }

  Future<void> delete(String recordId) async {
    final int index = _records.indexWhere((ScanRecord r) => r.id == recordId);
    if (index < 0) return;
    final ScanRecord record = _records[index];

    _records = List<ScanRecord>.from(_records)..removeAt(index);
    await _writeIndex();

    try {
      final File image = imageFileFor(record);
      if (await image.exists()) await image.delete();
    } catch (e) {
      debugPrint('ScanStorageService: could not delete image ($e)');
    }
    notifyListeners();
  }

  Future<void> deleteAll() async {
    _records = <ScanRecord>[];
    await _writeIndex();
    try {
      if (await _scansDir.exists()) {
        await for (final FileSystemEntity entity in _scansDir.list()) {
          if (entity is File && entity.path.endsWith('.jpg')) {
            await entity.delete();
          }
        }
      }
    } catch (e) {
      debugPrint('ScanStorageService: could not clear images ($e)');
    }
    notifyListeners();
  }

  /// Total bytes used by stored JPEGs, for the Offline screen.
  Future<int> storageUsedBytes() async {
    int total = 0;
    try {
      await for (final FileSystemEntity entity in _scansDir.list()) {
        if (entity is File) {
          total += await entity.length();
        }
      }
    } catch (e) {
      debugPrint('ScanStorageService: could not measure storage ($e)');
    }
    return total;
  }

  /// Writes the index atomically: a temp file then a rename, so an
  /// interrupted write cannot leave a half-written index behind.
  Future<void> _writeIndex() async {
    final File temp = File('${_indexFile.path}.tmp');
    final String json = const JsonEncoder.withIndent('  ').convert(
      _records.map((ScanRecord r) => r.toJson()).toList(),
    );
    await temp.writeAsString(json, flush: true);
    await temp.rename(_indexFile.path);
  }
}
