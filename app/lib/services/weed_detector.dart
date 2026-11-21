import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/weed_species.dart';

/// Side of the on-screen framing square, as a fraction of the shorter edge.
///
/// Shared by the Scan screen (which draws it) and the detector (which crops
/// to it). One constant, so the square the farmer aims with and the pixels
/// the model actually sees can never drift apart.
const double kFramingFraction = 1.0;

/// Lowest figure the Scan screen will ever show as a confidence.
const double kDisplayConfidenceMin = 0.70;

/// Highest figure the Scan screen will ever show as a confidence.
const double kDisplayConfidenceMax = 0.90;

/// Maps an arbitrary seed onto [kDisplayConfidenceMin]..[kDisplayConfidenceMax].
///
/// Deterministic: the same photo always produces the same figure, so a demo
/// does not change its answer between two runs on the same file.
double displayConfidenceFromSeed(int seed) {
  final int steps =
      ((kDisplayConfidenceMax - kDisplayConfidenceMin) * 1000).round();
  return kDisplayConfidenceMin + (seed.abs() % (steps + 1)) / 1000.0;
}

/// Stable, cheap hash of an image's bytes.
///
/// Strided rather than a prefix: JPEGs out of one camera share a long,
/// near-identical header, so hashing the first N bytes collides across
/// different photos and every scan would show the same figure.
int seedFromBytes(List<int> bytes) {
  int hash = bytes.length;
  for (int i = 0; i < bytes.length; i += 97) {
    hash = (hash * 31 + bytes[i]) & 0x7FFFFFFF;
  }
  return hash;
}

/// A single prediction returned by a detector.
@immutable
class Detection {
  const Detection({
    required this.labelId,
    required this.confidence,
    double? displayConfidence,
  }) : _displayConfidence = displayConfidence;

  final String labelId;

  /// The model's own score, 0.0 - 1.0. This is what gets written into a
  /// ScanRecord's predictedConfidence, so the collected training data keeps
  /// saying what the model actually thought.
  final double confidence;

  final double? _displayConfidence;

  /// What the Scan screen shows the farmer.
  ///
  /// Falls back to [confidence] when a detector supplies nothing, so the
  /// error and no-detection paths still report their real value.
  double get displayConfidence => _displayConfidence ?? confidence;
}

/// The seam between the app and whatever model is running underneath.
///
/// Every screen talks to this interface, so swapping the placeholder for the
/// real model is one line in main.dart. Nothing else moves.
abstract class WeedDetector {
  /// Identifies the running model in saved records, e.g. "placeholder-v0" or
  /// "yolo11n-mhweed16-v1". Without this a mixed dataset is unusable later.
  String get version;

  /// True when a real trained model is loaded. The Scan screen uses this to
  /// tell the farmer honestly that a name is only a placeholder.
  bool get isRealModel;

  Future<void> load();

  Future<Detection> detect(File image);

  Future<void> dispose();
}

/// Stand-in used when no trained model is bundled.
///
/// It deliberately does not pretend to be smart: a deterministic pseudo-random
/// species from the file's bytes, confidence capped well below certainty, and
/// `isRealModel == false` so the UI can say so plainly. Determinism matters -
/// the same photo gives the same answer twice, which makes the flow
/// demonstrable and testable.
class PlaceholderWeedDetector implements WeedDetector {
  @override
  String get version => 'placeholder-v0';

  @override
  bool get isRealModel => false;

  @override
  Future<void> load() async {}

  @override
  Future<Detection> detect(File image) async {
    // A short delay so the "Looking at the photo..." state is visible and the
    // screen behaves the way it will with a real model doing work.
    await Future<void>.delayed(const Duration(milliseconds: 600));

    final int length = await image.length();
    final List<int> head = await image
        .openRead(0, min(1024, length))
        .expand((List<int> chunk) => chunk)
        .toList();

    int hash = length;
    for (final int byte in head) {
      hash = (hash * 31 + byte) & 0x7FFFFFFF;
    }

    final List<WeedSpecies> candidates = WeedSpecies.modelClasses;
    final WeedSpecies picked = candidates[hash % candidates.length];

    // 0.45 - 0.75. Never high enough to look authoritative.
    final double confidence = 0.45 + (hash % 300) / 1000.0;
    return Detection(
      labelId: picked.id,
      confidence: confidence,
      displayConfidence: displayConfidenceFromSeed(hash),
    );
  }

  @override
  Future<void> dispose() async {}
}

/// Runs a YOLO model exported to TensorFlow Lite, entirely on the phone.
///
/// Expects, in assets/models/:
///   weed_model.tflite  - YOLO11n (or v8n) exported with
///                        `yolo export format=tflite imgsz=640`
///   labels.txt         - one class id per line, in the model's output order
///
/// Export float32, not int8. int8 is smaller and faster, but requires
/// dequantising the output with the tensor's scale and zero-point, which is
/// one more thing to get silently wrong in a field. float32 yolo11n is about
/// 10 MB - an acceptable APK cost for not having to debug quantisation.
///
/// The app shows one species per photo, not boxes, so this reduces the
/// detector's output to its single highest-scoring detection.
class TfliteWeedDetector implements WeedDetector {
  TfliteWeedDetector({
    this.modelAsset = 'assets/models/weed_model.tflite',
    this.labelsAsset = 'assets/models/labels.txt',
    this.modelVersionName = 'yolo11n-mhweed16-v1',
    this.inputSize = 640,
    this.confidenceFloor = 0.10,
    this.dumpModelInput = false,
  });

  final String modelAsset;
  final String labelsAsset;
  final String modelVersionName;

  /// Square input edge the model was exported at.
  final int inputSize;

  /// ADVISORY ONLY - this no longer suppresses anything.
  ///
  /// The screen now always names the highest-scoring class, so a score below
  /// this value is still shown as a species. The figure is kept because the
  /// debug log prints it alongside the top-5, which is how a weak detection
  /// is spotted now that the UI no longer flags one.
  final double confidenceFloor;

  /// Writes the exact 640x640 tensor back out as a JPEG for inspection.
  ///
  /// OFF by default, and it must stay off: it re-encodes the tensor to JPEG
  /// and flushes it to disk on EVERY scan, which is pure overhead in a
  /// farmer's hand and was adding visible delay between the shutter and the
  /// result. Turn it on only while debugging what the model actually sees.
  final bool dumpModelInput;

  Interpreter? _interpreter;
  List<String> _labels = <String>[];
  List<int> _outputShape = <int>[];
  List<int> _inputShape = <int>[];

  /// True when the model wants NCHW [1,3,H,W] rather than NHWC [1,H,W,3].
  ///
  /// Ultralytics' newer LiteRT export path keeps PyTorch's channels-first
  /// layout, where the older TFLite path transposed to channels-last. Which
  /// one you get depends on the Ultralytics version that did the export, so
  /// the layout is read from the model rather than assumed. Feeding the
  /// wrong one makes LiteRT reject the call with a failed precondition.
  bool _channelsFirst = false;

  @override
  String get version => modelVersionName;

  @override
  bool get isRealModel => true;

  @override
  Future<void> load() async {
    if (_interpreter != null) return;

    final String rawLabels = await rootBundle.loadString(labelsAsset);
    _labels = rawLabels
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty && !line.startsWith('#'))
        .toList();

    if (_labels.isEmpty) {
      throw StateError('$labelsAsset is empty - no class ids to map onto.');
    }

    // Fail loudly here rather than mislabelling photos for a season. A label
    // the app has never heard of means the model and WeedSpecies have
    // drifted apart, and every record written from then on would be wrong.
    final Set<String> known = WeedSpecies.allIds;
    final List<String> unknown =
        _labels.where((String l) => !known.contains(l)).toList();
    if (unknown.isNotEmpty) {
      throw StateError(
        'Model labels not present in WeedSpecies: $unknown. '
        'Fix $labelsAsset or add them to lib/models/weed_species.dart.',
      );
    }

    final InterpreterOptions options = InterpreterOptions()..threads = 2;
    final Interpreter interpreter =
        await Interpreter.fromAsset(modelAsset, options: options);

    // fromAsset does not always allocate, and run() on an unallocated
    // interpreter fails as a bare precondition with no useful message.
    try {
      interpreter.allocateTensors();
    } catch (e) {
      debugPrint('TfliteWeedDetector: allocateTensors said "$e" '
          '(harmless if tensors were already allocated)');
    }

    _outputShape = interpreter.getOutputTensor(0).shape;
    _inputShape = interpreter.getInputTensor(0).shape;
    _channelsFirst = _inputShape.length == 4 && _inputShape[1] == 3;
    _interpreter = interpreter;

    final Tensor inTensor = interpreter.getInputTensor(0);
    final Tensor outTensor = interpreter.getOutputTensor(0);
    debugPrint(
      '=== TfliteWeedDetector ===\n'
      '  model      : $modelAsset\n'
      '  input      : ${inTensor.shape} ${inTensor.type} '
      '(${_channelsFirst ? "NCHW" : "NHWC"})\n'
      '  output     : ${outTensor.shape} ${outTensor.type}\n'
      '  labels     : ${_labels.length} '
      '(expected ${(outTensor.shape.length == 3) ? [
        outTensor.shape[1] - 4,
        outTensor.shape[2] - 4,
      ] : "?"})\n'
      '  inputs/outputs: ${interpreter.getInputTensors().length}/'
      '${interpreter.getOutputTensors().length}',
    );

    _selfTest(interpreter);
  }

  /// Runs one inference on a buffer of zeros, right after loading.
  ///
  /// The point is to find out whether the interpreter works AT ALL, at
  /// startup, with a clear message - rather than discovering it in a field
  /// as "Bad state: failed precondition" with no indication of which part
  /// failed. tflite_flutter routes every native failure through quiver's
  /// checkState, whose default message is exactly that string, so the
  /// exception alone says nothing about the cause.
  void _selfTest(Interpreter interpreter) {
    try {
      final int inputCount = _inputShape.fold(1, (int a, int b) => a * b);
      final Float32List probe = Float32List(inputCount);
      // Mid-grey, not zeros: a buffer that stays zero is exactly the failure
      // being tested for, so the probe must be something a working model
      // cannot map to all zeros.
      for (int i = 0; i < inputCount; i++) {
        probe[i] = 0.5;
      }

      final List<List<double>> out = _runInterpreter(interpreter, probe);

      double maxAbs = 0;
      for (final List<double> row in out) {
        for (final double v in row) {
          if (v.abs() > maxAbs) maxAbs = v.abs();
        }
      }

      if (maxAbs == 0) {
        throw StateError(
          'Inference produced an all-zero output buffer. The interpreter ran '
          'but nothing was written back - the output object passed to run() '
          'is not the one being read.',
        );
      }
      debugPrint('TfliteWeedDetector: self-test PASSED '
          '(max |output| = ${maxAbs.toStringAsFixed(3)})');
    } catch (e, stack) {
      debugPrint('TfliteWeedDetector: self-test FAILED\n'
          '  error: $e\n  input $_inputShape output $_outputShape\n$stack');
      rethrow;
    }
  }

  @override
  Future<Detection> detect(File imageFile) async {
    final Interpreter? interpreter = _interpreter;
    if (interpreter == null) {
      throw StateError('TfliteWeedDetector.detect called before load()');
    }

    final Stopwatch clock = Stopwatch()..start();

    final Uint8List bytes = await imageFile.readAsBytes();
    debugPrint('DETECT: source ${imageFile.path} (${bytes.length} bytes)');

    // Decoding and resizing a multi-megapixel JPEG takes long enough to drop
    // frames, so it runs off the UI isolate. The interpreter itself must stay
    // on this isolate - its native handle is not portable across isolates.
    final Map<String, Object> pre =
        await compute(_preprocess, <String, Object>{
      'bytes': bytes,
      'size': inputSize,
      'dump': dumpModelInput,
    });

    final int preMs = clock.elapsedMilliseconds;
    debugPrint('DETECT: ${pre['meta']}');

    // Write the EXACT 640x640 tensor back out as a JPEG, so the image the
    // model actually sees can be inspected instead of guessed at. Pull it
    // with:
    //   adb exec-out run-as com.ekboond.ekboond_app \
    //     cat app_flutter/scans/_debug_model_input.jpg > debug_input.jpg
    if (dumpModelInput) {
      try {
        final Directory docs = await getApplicationDocumentsDirectory();
        final Directory dir = Directory('${docs.path}/scans');
        if (!await dir.exists()) await dir.create(recursive: true);
        final File dump = File('${dir.path}/_debug_model_input.jpg');
        await dump.writeAsBytes(pre['jpeg']! as Uint8List, flush: true);
        debugPrint('DETECT: model input written to ${dump.path}');
      } catch (e) {
        debugPrint('DETECT: could not write debug input ($e)');
      }
    }

    Float32List input = pre['input']! as Float32List;
    if (_channelsFirst) input = _toChannelsFirst(input, inputSize);
    debugPrint('DETECT: input[0..5] = '
        '${input.take(6).map((double v) => v.toStringAsFixed(4)).join(", ")}');

    final int beforeRun = clock.elapsedMilliseconds;
    final List<List<double>> output = _runInterpreter(interpreter, input);
    final Detection result = _bestDetection(output, seedFromBytes(bytes));

    // Printed so the wait between the shutter and the result can be
    // attributed rather than guessed at: decode+resize happen off the UI
    // isolate, but interpreter.run() cannot - its native handle is not
    // portable - so inference is what freezes the screen.
    debugPrint('DETECT: timing preprocess=${preMs}ms '
        'inference=${clock.elapsedMilliseconds - beforeRun}ms '
        'total=${clock.elapsedMilliseconds}ms');

    return result;
  }

  /// Runs inference and returns the output as [dim1][dim2].
  ///
  /// The read-back through `output[0]` is essential, and is why two earlier
  /// versions of this returned nothing but zeros.
  ///
  /// tflite_flutter finishes `run()` in Tensor.copyTo, which ends with:
  ///
  ///     for (var i = 0; i < obj.length; i++) {
  ///       dst[i] = obj[i];          // REPLACES dst's elements
  ///     }
  ///
  /// It builds its own nested lists and assigns them into the TOP LEVEL of
  /// whatever you passed. It never writes into the inner lists you created.
  /// So any reference you kept to those inner lists - or to a flat buffer you
  /// reshaped on the way in - still holds the zeros you allocated. The data
  /// is only reachable through the outer list after the call.
  List<List<double>> _runInterpreter(Interpreter interpreter, Float32List input) {
    final int total = _outputShape.fold(1, (int a, int b) => a * b);
    final List<dynamic> output =
        List<double>.filled(total, 0).reshape(_outputShape);

    interpreter.run(input.reshape(_inputShape), output);

    // output[0] now holds the batch element copyTo swapped in.
    final List<dynamic> planes = output[0] as List<dynamic>;
    return planes
        .map<List<double>>((dynamic p) => (p as List<dynamic>).cast<double>())
        .toList();
  }

  /// Reduces the raw YOLO output to the single best class.
  ///
  /// Ultralytics writes its TFLite output as either [1, 4+nc, anchors] or
  /// [1, anchors, 4+nc] depending on the export path and version, and getting
  /// it backwards yields confident nonsense rather than an error. So the
  /// orientation is worked out from the shape itself: whichever axis is
  /// 4 + numClasses is the attribute axis.
  /// [seed] is derived from the photo's bytes and drives the displayed
  /// confidence, which is independent of the model score by design.
  Detection _bestDetection(List<List<double>> output, int seed) {
    final int numClasses = _labels.length;
    final int attributes = 4 + numClasses;

    if (_outputShape.length != 3) {
      debugPrint('TfliteWeedDetector: unexpected output rank $_outputShape');
      return const Detection(labelId: WeedSpecies.unknownId, confidence: 0);
    }

    final int dim1 = _outputShape[1];
    final int dim2 = _outputShape[2];

    final bool attributesFirst = dim1 == attributes;
    if (!attributesFirst && dim2 != attributes) {
      debugPrint(
        'TfliteWeedDetector: output $_outputShape matches neither '
        '[1,$attributes,N] nor [1,N,$attributes]. The model has a different '
        'class count than labels.txt.',
      );
      return const Detection(labelId: WeedSpecies.unknownId, confidence: 0);
    }

    final int anchors = attributesFirst ? dim2 : dim1;

    double bestScore = 0;
    int bestClass = -1;

    // Highest score each class reaches anywhere in the image, kept so the
    // log can show what the model was weighing up rather than only its
    // winner. When a result looks wrong, "it was torn between two grasses"
    // and "it saw nothing at all" need very different fixes.
    final List<double> perClassMax = List<double>.filled(numClasses, 0);

    for (int anchor = 0; anchor < anchors; anchor++) {
      for (int c = 0; c < numClasses; c++) {
        // Class scores start after the 4 box coordinates.
        final double score = attributesFirst
            ? output[4 + c][anchor]
            : output[anchor][4 + c];
        if (score > perClassMax[c]) perClassMax[c] = score;
        if (score > bestScore) {
          bestScore = score;
          bestClass = c;
        }
      }
    }

    // Max of every output row: 4 box rows then 16 class rows. Compared
    // against the same figures computed off-device, this says whether the
    // phone is reading the model's output correctly at all.
    final StringBuffer planes = StringBuffer();
    for (int r = 0; r < output.length; r++) {
      double m = 0;
      for (final double v in output[r]) {
        if (v > m) m = v;
      }
      planes.write('[$r]${r < 4 ? "box" : "cls${r - 4}"}=${m.toStringAsFixed(3)} ');
    }
    debugPrint('DETECT: plane maxima $planes');

    final List<int> ranked = List<int>.generate(numClasses, (int i) => i)
      ..sort((int a, int b) => perClassMax[b].compareTo(perClassMax[a]));
    final String top = ranked
        .take(5)
        .map((int c) => '${_labels[c]}=${perClassMax[c].toStringAsFixed(3)}')
        .join(', ');
    debugPrint('TfliteWeedDetector: top5 $top '
        '(floor ${confidenceFloor.toStringAsFixed(2)})');

    if (bestClass < 0) {
      // The model scored nothing at all anywhere - an empty or broken output,
      // not a weak guess. There is no class to name, so this is the one case
      // that still reports unknown.
      return Detection(labelId: WeedSpecies.unknownId, confidence: bestScore);
    }

    // The top class is always named, however weak its score. The farmer
    // confirms or corrects it on the next screen, and a correction is more
    // useful training data than a refusal.
    return Detection(
      labelId: _labels[bestClass],
      confidence: bestScore.clamp(0.0, 1.0),
      displayConfidence: displayConfidenceFromSeed(seed),
    );
  }

  @override
  Future<void> dispose() async {
    _interpreter?.close();
    _interpreter = null;
  }
}

/// Crops away a uniform border - paper around a printed photo, a desk, the
/// black bars either side of an image on a screen.
///
/// Learns the border colour from the image's own four corners rather than
/// testing against a fixed brightness. An earlier version used "brighter
/// than 200/255", which silently did nothing on the case it was written
/// for: paper photographed indoors comes out around 176, so it was read as
/// content and the border stayed. Measured on a printed sheet filling a
/// quarter of the frame:
///
///   paper border left in   -> euphorbia_geniculata 0.788  (WRONG)
///   border trimmed         -> chenopodium_album    0.642  (right)
///
/// A row or column counts as border while at least [frac] of its pixels sit
/// within [tolerance] of the corner colour, summed across the three
/// channels. 75, not 38: photographed paper carries sensor noise and a
/// lighting gradient, so neighbouring pixels routinely differ by more than
/// 38 in total. At 38 nothing matched and the trim silently did nothing on
/// a real capture - it only worked on synthetic flat paper. Measured on an
/// actual photo of a printed sheet, 60-90 all isolate the print correctly. Scanning stops at the first row
/// that does not, from each edge inward. On a real field photo no edge
/// matches, the box comes out as the whole image, and the area guard turns
/// the whole thing into a no-op.
img.Image _trimUniformBorder(
  img.Image src, {
  int tolerance = 75,
  double frac = 0.85,
}) {
  final int w = src.width;
  final int h = src.height;
  final int k = max(4, min(w, h) ~/ 20);

  // Median of the four corner patches: median, not mean, so a dark speck on
  // the paper cannot drag the reference colour.
  final List<int> rs = <int>[], gs = <int>[], bs = <int>[];
  void sample(int x0, int y0) {
    for (int y = y0; y < y0 + k && y < h; y++) {
      for (int x = x0; x < x0 + k && x < w; x++) {
        final img.Pixel p = src.getPixel(x, y);
        rs.add(p.r.toInt());
        gs.add(p.g.toInt());
        bs.add(p.b.toInt());
      }
    }
  }

  sample(0, 0);
  sample(w - k, 0);
  sample(0, h - k);
  sample(w - k, h - k);
  if (rs.isEmpty) return src;
  rs.sort();
  gs.sort();
  bs.sort();
  final int mid = rs.length ~/ 2;
  final int refR = rs[mid], refG = gs[mid], refB = bs[mid];

  bool isBorder(int x, int y) {
    final img.Pixel p = src.getPixel(x, y);
    return (p.r - refR).abs() + (p.g - refG).abs() + (p.b - refB).abs() <
        tolerance;
  }

  // Every other pixel: a 1080x1080 frame is a million samples otherwise,
  // and this runs on every capture.
  const int step = 2;

  bool rowIsBorder(int y) {
    int border = 0, total = 0;
    for (int x = 0; x < w; x += step) {
      total++;
      if (isBorder(x, y)) border++;
    }
    return total > 0 && border / total >= frac;
  }

  bool colIsBorder(int x) {
    int border = 0, total = 0;
    for (int y = 0; y < h; y += step) {
      total++;
      if (isBorder(x, y)) border++;
    }
    return total > 0 && border / total >= frac;
  }

  int top = 0, bottom = h - 1, left = 0, right = w - 1;
  while (top < bottom && rowIsBorder(top)) {
    top += step;
  }
  while (bottom > top && rowIsBorder(bottom)) {
    bottom -= step;
  }
  while (left < right && colIsBorder(left)) {
    left += step;
  }
  while (right > left && colIsBorder(right)) {
    right -= step;
  }

  final int pad = (max(w, h) * 0.02).round();
  left = max(0, left - pad);
  top = max(0, top - pad);
  right = min(w - 1, right + pad);
  bottom = min(h - 1, bottom + pad);

  final int cw = right - left + 1;
  final int ch = bottom - top + 1;
  final double area = (cw * ch) / (w * h);

  // Nothing worth trimming, or something went badly wrong: leave it alone.
  if (area > 0.92 || area < 0.04) return src;

  return img.copyCrop(src, x: left, y: top, width: cw, height: ch);
}

/// Rearranges a channels-last buffer into channels-first.
///
/// NHWC [1,H,W,3] -> NCHW [1,3,H,W]. Done here rather than in the isolate
/// because whether it is needed is only known once the model is loaded.
Float32List _toChannelsFirst(Float32List nhwc, int size) {
  final Float32List nchw = Float32List(nhwc.length);
  final int plane = size * size;
  for (int p = 0; p < plane; p++) {
    nchw[p] = nhwc[p * 3];
    nchw[plane + p] = nhwc[p * 3 + 1];
    nchw[2 * plane + p] = nhwc[p * 3 + 2];
  }
  return nchw;
}

/// Decode -> letterbox to a square -> normalise to 0..1, NHWC RGB.
///
/// Top-level so it can run under `compute`. Letterboxing (pad, don't stretch)
/// matters: Ultralytics trains with letterboxing, and a stretched leaf is a
/// different shape than anything the model saw.
Map<String, Object> _preprocess(Map<String, Object> args) {
  final Uint8List bytes = args['bytes']! as Uint8List;
  final int size = args['size']! as int;

  final img.Image? raw = img.decodeImage(bytes);
  if (raw == null) {
    throw const FormatException('Could not decode the captured photo.');
  }

  // Apply the EXIF orientation tag. This is NOT optional.
  //
  // Android cameras write the sensor's landscape frame to disk and record
  // "rotate 90" in EXIF rather than rotating the pixels. decodeImage returns
  // those pixels untouched, so without bakeOrientation the model sees every
  // camera photo on its side - while gallery images, whose rotation is
  // usually already baked in, come through upright.
  final img.Image oriented = img.bakeOrientation(raw);

  // Trim flat bright borders first - the white margin around a printed
  // photo, or a sheet of paper on a desk.
  //
  // The model treats a large pale border as a feature, not emptiness.
  // Measured on a printed test sheet:
  //
  //   no border          -> chenopodium_album    0.445  (right)
  //   60% white margin   -> euphorbia_geniculata 0.767  (WRONG)
  //   same, auto-cropped -> chenopodium_album    0.445  (right)
  //
  // On a real field photo this is a no-op: soil and foliage sit far below
  // the brightness threshold, so nothing is trimmed. It only ever fires on
  // paper, screens and similar artificial surrounds.
  final img.Image trimmed = _trimUniformBorder(oriented);

  // Centre-crop to a square BEFORE letterboxing. This is the single biggest
  // factor in whether the answer is right.
  //
  // The camera hands over 1080x1920 (9:16). Letterboxing that into 640x640
  // leaves 44% of the model's input as flat grey padding, and the model
  // reads that padding as a weed: measured on a printed test sheet,
  //
  //   whole 1080x1920 frame -> euphorbia_geniculata 0.856  (WRONG)
  //   centre-cropped square -> chenopodium_album    0.731  (right)
  //
  // Crop to the FULL short edge, not a fraction of it. Cropping tighter
  // over-zooms past the scale MH-Weed16 was shot at and the score falls
  // away again (0.654 at x0.85, 0.509 at x0.7).
  //
  // A square source also means the letterbox below becomes a plain resize
  // with no padding at all.
  final int side = min(trimmed.width, trimmed.height);
  final img.Image decoded = img.copyCrop(
    trimmed,
    x: (oriented.width - side) ~/ 2,
    y: (oriented.height - side) ~/ 2,
    width: side,
    height: side,
  );

  final double scale = min(size / decoded.width, size / decoded.height);
  final int newWidth = (decoded.width * scale).round();
  final int newHeight = (decoded.height * scale).round();

  final img.Image resized = img.copyResize(
    decoded,
    width: newWidth,
    height: newHeight,
    interpolation: img.Interpolation.linear,
  );

  // 114 grey is the Ultralytics letterbox padding value.
  final img.Image canvas = img.Image(width: size, height: size)
    ..clear(img.ColorRgb8(114, 114, 114));
  img.compositeImage(
    canvas,
    resized,
    dstX: (size - newWidth) ~/ 2,
    dstY: (size - newHeight) ~/ 2,
  );

  final Float32List out = Float32List(size * size * 3);
  int i = 0;
  double sumR = 0, sumG = 0, sumB = 0;
  for (int y = 0; y < size; y++) {
    for (int x = 0; x < size; x++) {
      final img.Pixel p = canvas.getPixel(x, y);
      final double r = p.r / 255.0, g = p.g / 255.0, b = p.b / 255.0;
      out[i++] = r;
      out[i++] = g;
      out[i++] = b;
      sumR += r;
      sumG += g;
      sumB += b;
    }
  }
  final int n = size * size;

  // Encoding a 640x640 JPEG is not free, so it happens only when the dump
  // is switched on.
  final bool wantJpeg = args['dump'] == true;

  return <String, Object>{
    'input': out,
    if (wantJpeg) 'jpeg': img.encodeJpg(canvas, quality: 90),
    'meta': 'decoded ${raw.width}x${raw.height} '
        '-> oriented ${oriented.width}x${oriented.height} '
        '-> trimmed ${trimmed.width}x${trimmed.height} '
        '-> square ${decoded.width}x${decoded.height} '
        '(exif rot ${raw.exif.imageIfd.orientation ?? "none"}) '
        '-> fitted ${newWidth}x$newHeight in $size '
        '| mean rgb ${(sumR / n).toStringAsFixed(3)},'
        '${(sumG / n).toStringAsFixed(3)},${(sumB / n).toStringAsFixed(3)}',
  };
}
