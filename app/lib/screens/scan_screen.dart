import 'dart:io';

import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/scan_record.dart';
import '../models/weed_species.dart';
import '../models/weedicide.dart';
import '../services/scan_storage_service.dart';
import '../services/settings_service.dart';
import '../services/weed_detector.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';
import 'crop_screen.dart';
import 'gallery_screen.dart';

/// Camera -> detect -> confirm or correct -> save.
///
/// The flow is deliberately two-tap for the common case ("take photo", "yes
/// correct") and never dead-ends: an unsure farmer can always pick
/// "Other / I do not know" and the photo is still kept. A photo with an
/// honest "unknown" label is far more useful as training data than a photo
/// the farmer abandoned because the app demanded an answer they did not have.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

/// saved is not a dead end: the farmer has just told us what the plant is,
/// which is the moment the weedicide advice is worth the most. Dropping
/// straight back to the camera threw that away.
enum _Stage { camera, analysing, confirm, correcting, saved }

class _ScanScreenState extends State<ScanScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  Future<void>? _initFuture;
  String? _cameraError;

  _Stage _stage = _Stage.camera;

  /// True when _captured came from the gallery: it is the farmer's own
  /// file, so discarding a shot must not delete it from their library.
  bool _keepSourceOnDiscard = false;
  File? _captured;
  Detection? _detection;

  /// The label the record was actually saved under - the model's guess if
  /// the farmer confirmed it, their correction if they did not. The advice
  /// on the saved screen follows this, not the prediction.
  String? _savedLabelId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setUpCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  /// Android reclaims the camera when the app goes to the background. Without
  /// this the preview comes back black after a phone call or a screen lock.
  ///
  /// Deliberately NOT on AppLifecycleState.inactive. On Android `inactive`
  /// fires for anything transient that steals focus - the notification
  /// shade, a permission dialog, a Samsung floating panel - and tearing the
  /// camera down for each of those puts CameraX into a close-then-reopen
  /// churn. That is the documented cause of
  ///
  ///   "Bad state: failed precondition"
  ///
  /// on takePicture. Only `paused` and `hidden` mean the app has genuinely
  /// gone away, and only then is releasing the camera correct.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CameraController? controller = _controller;

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (controller == null) return;
        _controller = null;
        _initFuture = null;
        // setState matters: without it the widget tree keeps rendering a
        // CameraPreview bound to a controller that is being disposed.
        if (mounted) setState(() {});
        controller.dispose();
      case AppLifecycleState.resumed:
        if (_controller == null) _setUpCamera();
      case AppLifecycleState.inactive:
        break;
    }
  }

  Future<void> _setUpCamera() async {
    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() => _cameraError = 'no_camera');
        return;
      }

      final CameraDescription back = cameras.firstWhere(
        (CameraDescription c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final CameraController controller = CameraController(
        back,
        // veryHigh (~1920x1080), not medium (720x480): MH-Weed16 was shot
        // at 1920x1080, so this matches the training imagery, where medium
        // gave the model about an eighth of those pixels. Not max - a 12MP
        // frame is slow to write and fills a cheap phone in an afternoon.
        //
        // Caveat: reasoning, not measurement. The detector resizes to
        // 640x640 regardless, so the gain is in how much real sensor detail
        // survives that resize, which cannot be tested by simulating it
        // from an already-small file.
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      final Future<void> init = controller.initialize();
      if (!mounted) {
        await init;
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initFuture = init;
        _cameraError = null;
      });
      await init;
      if (mounted) setState(() {});
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraError = e.code == 'CameraAccessDenied'
            ? 'permission'
            : 'no_camera';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraError = 'no_camera');
    }
  }

  Future<void> _capture() async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    // Guards the "takePicture was called before the previous capture
    // returned" exception when an impatient thumb double-taps.
    if (controller.value.isTakingPicture) return;

    try {
      final XFile shot = await _takePictureWithRetry(controller);
      await _analyse(File(shot.path));
    } catch (e) {
      if (!mounted) return;
      setState(() => _stage = _Stage.camera);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not take the photo: $e')),
      );
    }
  }

  /// Lets the farmer pick an existing photo instead of using the camera.
  /// The file is theirs, so it is never deleted on retake.
  Future<void> _pickFromGallery() async {
    try {
      final XFile? picked =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      await _analyse(File(picked.path), keepSource: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _stage = _Stage.camera);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the photo: $e')),
      );
    }
  }

  /// Shared by the camera and the gallery: show the photo, run the
  /// detector, move to the confirm step.
  ///
  /// A detector failure is the MODEL, not the camera, so it gets its own
  /// message and falls back to an unknown label. The photo exists at this
  /// point, so the farmer can still correct it rather than lose the capture.
  Future<void> _analyse(File image, {bool keepSource = false}) async {
    if (!mounted) return;
    setState(() {
      _captured = image;
      _keepSourceOnDiscard = keepSource;
      _stage = _Stage.analysing;
    });

    final WeedDetector detector = context.read<WeedDetector>();

    Detection result;
    try {
      result = await detector.detect(image);
    } catch (e, stack) {
      debugPrint('Detection failed: $e\n$stack');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not identify the plant: $e'),
          duration: const Duration(seconds: 8),
        ),
      );
      result = const Detection(
        labelId: WeedSpecies.unknownId,
        confidence: 0,
      );
    }

    if (!mounted) return;
    setState(() {
      _detection = result;
      _stage = _Stage.confirm;
    });
  }

  /// Takes a picture, rebuilding the camera once if CameraX refuses.
  ///
  /// Even with the lifecycle handling above, the camera can still be
  /// momentarily unready - the OS hands it to another app, or a capture
  /// session is still being reconfigured. CameraX reports that as a
  /// precondition failure rather than something retryable, so the recovery
  /// is to tear the controller down, build a fresh one, and try once more.
  /// Failing twice is a real error and propagates.
  Future<XFile> _takePictureWithRetry(CameraController controller) async {
    try {
      return await controller.takePicture();
    } on CameraException catch (e) {
      debugPrint('takePicture failed (${e.code}) - rebuilding the camera');

      await controller.dispose();
      _controller = null;
      _initFuture = null;
      await _setUpCamera();

      final CameraController? rebuilt = _controller;
      if (rebuilt == null) rethrow;
      await _initFuture;
      if (!rebuilt.value.isInitialized) rethrow;

      // A beat for the capture session to settle before asking again.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return rebuilt.takePicture();
    }
  }

  Future<void> _retake() async {
    final File? rejected = _captured;
    setState(() {
      _captured = null;
      _detection = null;
      _stage = _Stage.camera;
    });

    // Discard the rejected shot so the camera cache does not grow unbounded.
    // Done after the state change so the UI never waits on file I/O, and
    // swallowed on failure - a leftover cache file is not worth an error.
    if (rejected == null || _keepSourceOnDiscard) return;
    try {
      if (await rejected.exists()) await rejected.delete();
    } catch (_) {
      // Intentionally ignored.
    }
  }

  Future<void> _save({required String labelId, required bool confirmed}) async {
    final File? image = _captured;
    final Detection? detection = _detection;
    if (image == null || detection == null) return;

    final SettingsService settings = context.read<SettingsService>();
    final ScanStorageService storage = context.read<ScanStorageService>();
    final WeedDetector detector = context.read<WeedDetector>();

    final ScanRecord record = await storage.add(
      sourceImage: image,
      labelId: labelId,
      predictedLabelId: detection.labelId,
      predictedConfidence: detection.confidence,
      farmerConfirmed: confirmed,
      modelVersion: detector.version,
      cropName: settings.cropName,
    );

    if (!mounted) return;

    setState(() {
      // add() copies the photo into app storage and deletes the camera
      // cache file, so _captured has to be repointed at the stored copy or
      // the preview would be showing a file that no longer exists. It must
      // never be deleted on the way out either - hence keepSource.
      _captured = storage.imageFileFor(record);
      _keepSourceOnDiscard = true;
      _savedLabelId = labelId;
      _stage = _Stage.saved;
    });
  }

  /// Leaves the saved screen for a fresh capture. Not _retake: that deletes
  /// the photo it is leaving behind, and this one is in the dataset now.
  void _startAgain() {
    setState(() {
      _captured = null;
      _detection = null;
      _savedLabelId = null;
      _keepSourceOnDiscard = false;
      _stage = _Stage.camera;
    });
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('scan_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => switch (_stage) {
              _Stage.camera =>
                '${settings.t('scan_title')}. ${settings.t('scan_instruction')}',
              _Stage.analysing => settings.t('scan_analysing'),
              _Stage.confirm => _confirmSpeech(settings),
              _Stage.correcting => settings.t('scan_pick_label'),
              _Stage.saved => _savedSpeech(settings),
            },
          ),
        ],
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.camera => _buildCamera(settings),
          _Stage.analysing => _buildAnalysing(settings),
          _Stage.confirm => _buildConfirm(settings),
          _Stage.correcting => _buildCorrecting(settings),
          _Stage.saved => _buildSaved(settings),
        },
      ),
    );
  }

  String _confirmSpeech(SettingsService settings) {
    final Detection? detection = _detection;
    if (detection == null) return '';
    final String name = WeedSpecies.byId(detection.labelId)
        .displayName(settings.languageCode);
    final StringBuffer speech = StringBuffer()
      ..write('${settings.t('scan_result_title')}: $name. ')
      ..write(settings.t('scan_is_this_right'));

    // A farmer who cannot read the screen is exactly the one who needs the
    // dose spoken, so the recommendation is read out too - under the same
    // real-model condition the card itself uses.
    if (context.read<WeedDetector>().isRealModel) {
      final WeedicideResult result = WeedicideAdvice.lookUp(
        weedId: detection.labelId,
        cropName: settings.cropName,
      );
      final WeedicideAdvice? advice = result.advice;
      if (advice != null) {
        speech
          ..write('. ${settings.t('wd_title')}: ${advice.product}. ')
          ..write('${settings.t('wd_dose_tank')}: ${advice.dosePerTank}. ')
          ..write('${settings.t('wd_when')}: ')
          ..write(settings.t(advice.timingKey))
          ..write(' ${settings.t('wd_safety_ppe')}');
      }
    }
    return speech.toString();
  }

  Widget _buildCamera(SettingsService settings) {
    final String? error = _cameraError;
    if (error != null) {
      return _ErrorPanel(
        message: error == 'permission'
            ? settings.t('scan_permission_denied')
            : settings.t('scan_no_camera'),
        onRetry: _setUpCamera,
        onPick: _pickFromGallery,
        pickLabel: settings.t('scan_pick'),
      );
    }

    final CameraController? controller = _controller;
    if (controller == null || _initFuture == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<void>(
      future: _initFuture,
      builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            !controller.value.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          children: <Widget>[
            Expanded(
              child: ClipRect(
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // AspectRatio, not FittedBox(BoxFit.cover).
                      //
                      // cover works by making the child LARGER than its box
                      // and relying on a clip to hide the overflow - but the
                      // camera preview is an Android platform view, which
                      // does not reliably honour a Flutter clip, so the
                      // overflow painted straight over the instruction text
                      // below. AspectRatio instead sizes the preview to fit
                      // INSIDE the available space, so there is no overflow
                      // to clip. The cost is letterboxing on the short edge,
                      // which the black background makes look deliberate.
                      //
                      // The reciprocal is correct: the controller reports its
                      // aspect ratio in the sensor's landscape orientation,
                      // and this screen is locked to portrait.
                      Center(
                        child: AspectRatio(
                          aspectRatio: 1 / controller.value.aspectRatio,
                          child: CameraPreview(controller),
                        ),
                      ),
                      const _FramingGuide(),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 10),
              child: Text(
                settings.t('scan_instruction'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.inkSoft,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _capture,
                    icon: const Icon(Icons.camera_alt_rounded, size: 28),
                    label: Text(settings.t('scan_capture')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _pickFromGallery,
                    icon: const Icon(Icons.photo_library_outlined, size: 26),
                    label: Text(settings.t('scan_pick')),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAnalysing(SettingsService settings) {
    return Column(
      children: <Widget>[
        Expanded(child: _CapturedPreview(file: _captured)),
        Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: <Widget>[
              const CircularProgressIndicator(color: AppColors.darkGreen),
              const SizedBox(height: 18),
              Text(
                settings.t('scan_analysing'),
                style: const TextStyle(fontSize: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConfirm(SettingsService settings) {
    final Detection detection = _detection!;
    final WeedSpecies species = WeedSpecies.byId(detection.labelId);
    final bool realModel = context.read<WeedDetector>().isRealModel;

    return Column(
      children: <Widget>[
        Expanded(flex: 4, child: _CapturedPreview(file: _captured)),
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            children: <Widget>[
              Text(
                settings.t('scan_result_title'),
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.inkSoft,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                species.displayName(settings.languageCode),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              Text(
                species.scientificName,
                style: const TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              // The placeholder's score is as made up as its species, so the
              // bar only appears when a trained model is running.
              if (realModel)
                _ConfidenceBar(
                  value: detection.confidence,
                  label: settings.t('scan_confidence'),
                ),
              if (!realModel) ...<Widget>[
                const SizedBox(height: 16),
                _NoticeBanner(text: settings.t('scan_model_missing')),
              ],
              const SizedBox(height: 22),
              Text(
                settings.t('scan_is_this_right'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.check_rounded, size: 28),
                label: Text(settings.t('scan_yes_correct')),
                onPressed: () =>
                    _save(labelId: detection.labelId, confirmed: true),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 26),
                label: Text(settings.t('scan_no_wrong')),
                onPressed: () => setState(() => _stage = _Stage.correcting),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded),
                label: Text(settings.t('scan_retake')),
                onPressed: _retake,
              ),
              // The weedicide card sits BELOW the confirm buttons on purpose.
              // It is long - product, four dose lines, timing, and a safety
              // block - and when it came first the farmer had to scroll past
              // all of it to reach "Yes, correct". The identification is the
              // question being asked; the dose is what follows from the
              // answer.
              // Only with a real model: see _WeedicideCard's note on why a
              // recommendation off the placeholder detector is worse than
              // none at all.
              if (realModel) ...<Widget>[
                const SizedBox(height: 20),
                _WeedicideCard(
                  weedId: detection.labelId,
                  result: WeedicideAdvice.lookUp(
                    weedId: detection.labelId,
                    cropName: settings.cropName,
                  ),
                  settings: settings,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _savedSpeech(SettingsService settings) {
    final String? labelId = _savedLabelId;
    if (labelId == null) return settings.t('scan_saved');
    final String name =
        WeedSpecies.byId(labelId).displayName(settings.languageCode);
    final StringBuffer speech = StringBuffer()
      ..write('${settings.t('scan_saved')}. $name.');

    final WeedicideResult result = WeedicideAdvice.lookUp(
      weedId: labelId,
      cropName: settings.cropName,
    );
    final WeedicideAdvice? advice = result.advice;
    if (advice != null) {
      speech
        ..write(' ${settings.t('wd_title')}: ${advice.product}. ')
        ..write('${settings.t('wd_dose_tank')}: ${advice.dosePerTank}. ')
        ..write(settings.t(advice.timingKey));
    }
    return speech.toString();
  }

  /// What the farmer sees after confirming or correcting the name.
  ///
  /// The photo is saved and the screen stays put, because this is the
  /// moment the advice matters most: the plant now has a name the farmer
  /// agreed with, so the weedicide shown under it is the one for the weed
  /// in front of them. Returning straight to the camera - which is what
  /// this used to do - threw that away and made the dose something you had
  /// to scroll back to before committing.
  Widget _buildSaved(SettingsService settings) {
    final String labelId = _savedLabelId ?? WeedSpecies.unknownId;
    final WeedSpecies species = WeedSpecies.byId(labelId);
    final bool realModel = context.read<WeedDetector>().isRealModel;

    return Column(
      children: <Widget>[
        Expanded(flex: 3, child: _CapturedPreview(file: _captured)),
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: <Widget>[
              _SavedBanner(text: settings.t('scan_saved')),
              const SizedBox(height: 16),
              Text(
                species.displayName(settings.languageCode),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              Text(
                species.scientificName,
                style: const TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: AppColors.inkSoft,
                ),
              ),
              if (realModel) ...<Widget>[
                const SizedBox(height: 18),
                _WeedicideCard(
                  weedId: labelId,
                  result: WeedicideAdvice.lookUp(
                    weedId: labelId,
                    cropName: settings.cropName,
                  ),
                  settings: settings,
                ),
              ],
              const SizedBox(height: 22),
              FilledButton.icon(
                icon: const Icon(Icons.photo_camera_rounded, size: 28),
                label: Text(settings.t('scan_capture')),
                onPressed: _startAgain,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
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
        ),
      ],
    );
  }

  Widget _buildCorrecting(SettingsService settings) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(
            settings.t('scan_pick_label'),
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: WeedSpecies.all.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (BuildContext context, int index) {
              final WeedSpecies species = WeedSpecies.all[index];
              final bool sentinel = species.id == WeedSpecies.unknownId ||
                  species.id == WeedSpecies.cropId;

              return AppCard(
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  title: Text(
                    species.displayName(settings.languageCode),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  subtitle: sentinel
                      ? null
                      : Text(
                          species.scientificName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontStyle: FontStyle.italic,
                            color: AppColors.inkSoft,
                          ),
                        ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 28),
                  onTap: () => _save(labelId: species.id, confirmed: false),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: OutlinedButton(
            onPressed: () => setState(() => _stage = _Stage.confirm),
            child: Text(settings.t('common_back')),
          ),
        ),
      ],
    );
  }
}

/// The square framing overlay on the live preview.
///
/// Sized from kFramingFraction, the SAME constant the detector crops to, so
/// what the farmer frames is exactly what the model is given. These were
/// once independent - the square was decoration and the model silently got
/// the whole frame - which made the on-screen instruction false.
class _FramingGuide extends StatelessWidget {
  const _FramingGuide();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: FractionallySizedBox(
          widthFactor: kFramingFraction,
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.leafGreen, width: 3),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CapturedPreview extends StatelessWidget {
  const _CapturedPreview({required this.file});

  final File? file;

  @override
  Widget build(BuildContext context) {
    final File? image = file;
    if (image == null) return const SizedBox.shrink();
    return Container(
      color: Colors.black,
      width: double.infinity,
      child: Image.file(image, fit: BoxFit.contain),
    );
  }
}

class _ConfidenceBar extends StatelessWidget {
  const _ConfidenceBar({required this.value, required this.label});

  final double value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final double clamped = value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(fontSize: 14, color: AppColors.inkSoft),
            ),
            Text(
              '${(clamped * 100).round()}%',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 12,
            backgroundColor: const Color(0xFFE2E2DA),
            valueColor: AlwaysStoppedAnimation<Color>(
              clamped >= 0.8
                  ? AppColors.darkGreen
                  : clamped >= 0.5
                      ? AppColors.leafGreenDim
                      : AppColors.warning,
            ),
          ),
        ),
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4DF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.info_outline_rounded,
              color: AppColors.warning, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    required this.onRetry,
    this.onPick,
    this.pickLabel,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onPick;
  final String? pickLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.no_photography_outlined,
                size: 64, color: AppColors.inkSoft),
            const SizedBox(height: 18),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.4),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
            if (onPick != null) ...<Widget>[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined, size: 26),
                label: Text(pickLabel ?? 'Choose a saved photo'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What to spray, once the weed has a name.
///
/// Four states, all of them visible. A blank space where a recommendation
/// should be would be read as "nothing needed", so the no-crop and no-data
/// cases get their own cards saying what is missing and what to do about it.
///
/// Deliberately shown only when a real model is loaded: with the placeholder
/// detector the species name is pseudo-random, and a chemical recommendation
/// hung off a pseudo-random name is worse than no recommendation.
class _WeedicideCard extends StatelessWidget {
  const _WeedicideCard({
    required this.weedId,
    required this.result,
    required this.settings,
  });

  final String weedId;
  final WeedicideResult result;
  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    // A switch expression rather than a statement, so adding a status to
    // WeedicideStatus is a compile error here instead of a silently blank
    // card.
    return switch (result.status) {
      WeedicideStatus.noCropSet => _WeedicideCropTable(
          weedId: weedId,
          message: settings.t('wd_no_crop'),
          settings: settings,
          action: OutlinedButton.icon(
            icon: const Icon(Icons.edit_rounded, size: 24),
            label: Text(settings.t('wd_set_crop')),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext _) => const CropScreen(),
              ),
            ),
          ),
        ),
      WeedicideStatus.noneForCrop => _WeedicideCropTable(
          weedId: weedId,
          message: settings.t('wd_unknown_crop'),
          settings: settings,
        ),
      WeedicideStatus.noneForWeed => _Advisory(
          icon: Icons.help_outline_rounded,
          text: settings.t('wd_none_for_weed'),
        ),
      WeedicideStatus.found => _buildAdvice(result.advice!),
    };
  }

  Widget _buildAdvice(WeedicideAdvice advice) {
    final String? mixNoteKey = advice.mixNoteKey;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Dark header so the card reads as an instruction, not a note.
          Container(
            color: AppColors.darkGreen,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: <Widget>[
                const Icon(Icons.water_drop_rounded,
                    color: AppColors.leafGreen, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    settings.t('wd_title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _CropChip(
                  label: settings.t('wd_for_crop'),
                  crop: settings.t(advice.cropNameKey),
                ),
                const SizedBox(height: 14),
                Text(
                  settings.t('wd_product'),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.inkSoft,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                // Left in Latin script on purpose: this is what is printed
                // on the pack the farmer has to find in a shop.
                Text(
                  advice.product,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${settings.t('wd_sold_as')}: ${advice.soldAs}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.inkSoft,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 16),
                _DoseRow(
                  label: settings.t('wd_dose_acre'),
                  value: advice.dosePerAcre,
                  strong: true,
                ),
                _DoseRow(
                  label: settings.t('wd_dose_litre'),
                  value: advice.dosePerLitre,
                ),
                _DoseRow(
                  label: settings.t('wd_dose_tank'),
                  value: advice.dosePerTank,
                  strong: true,
                ),
                _DoseRow(
                  label: settings.t('wd_water'),
                  value: advice.waterPerAcre,
                ),
                if (mixNoteKey != null) ...<Widget>[
                  const SizedBox(height: 12),
                  _NoticeBanner(text: settings.t(mixNoteKey)),
                ],
                const SizedBox(height: 16),
                Text(
                  settings.t('wd_when'),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.inkSoft,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  settings.t(advice.timingKey),
                  style: const TextStyle(fontSize: 16, height: 1.35),
                ),
                const SizedBox(height: 18),
                _SafetyBlock(settings: settings),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "For your crop - Wheat". Shown first, because the crop is what makes the
/// rest of the card right or wrong.
class _CropChip extends StatelessWidget {
  const _CropChip({required this.label, required this.crop});

  final String label;
  final String crop;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEDF7E6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.leafGreenDim),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.grass_rounded,
              size: 20, color: AppColors.leafGreenDim),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$label: $crop',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.darkGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One label/value line of the dose table. Laid out as a row with the value
/// right-aligned rather than as a DataTable: the labels are long in Kannada
/// and Telugu and a real table would overflow a 5" screen.
class _DoseRow extends StatelessWidget {
  const _DoseRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;

  /// The two figures a farmer actually measures with - emphasised so they
  /// survive being read at arm's length in sunlight.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: strong ? 16 : 15,
                height: 1.3,
                color: strong ? AppColors.ink : AppColors.inkSoft,
                fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: strong ? 20 : 16,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: strong ? AppColors.darkGreen : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// The four lines that must appear beside any dose: protective kit, weather,
/// the label, and confirming with a dealer or KVK. Red-tinted rather than
/// tucked into small print, because this is the part that protects the
/// person holding the lance.
class _SafetyBlock extends StatelessWidget {
  const _SafetyBlock({required this.settings});

  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFDEDEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.danger),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.warning_amber_rounded,
                  color: AppColors.danger, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  settings.t('wd_safety_title'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final String key in const <String>[
            'wd_safety_ppe',
            'wd_safety_wind',
            'wd_safety_label',
            'wd_safety_confirm',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('•  ', style: TextStyle(fontSize: 15)),
                  Expanded(
                    child: Text(
                      settings.t(key),
                      style: const TextStyle(fontSize: 15, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The card shown when the app cannot answer: no crop set, or no reviewed
/// entry for this weed or crop.
class _Advisory extends StatelessWidget {
  const _Advisory({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(icon, color: AppColors.inkSoft, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 16, height: 1.35),
                  ),
                ),
              ],
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown when the app cannot narrow it to one row: no crop set, or a crop
/// that is not in the table.
///
/// It lists every crop with its chemical rather than sending the farmer
/// away to ask someone. "Ask your dealer" is useless to a person standing
/// in a field with a weed in their hand - but a single recommendation with
/// no crop behind it would be worse than useless, because the chemicals
/// here are not interchangeable: metsulfuron on soybean, or atrazine on
/// cotton, kills the crop. So the farmer picks their own row, and the
/// safety block still asks them to check the label before buying.
class _WeedicideCropTable extends StatelessWidget {
  const _WeedicideCropTable({
    required this.weedId,
    required this.message,
    required this.settings,
    this.action,
  });

  final String weedId;
  final String message;
  final SettingsService settings;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final List<WeedicideAdvice> rows = WeedicideAdvice.all
        .where((WeedicideAdvice a) => a.weedId == weedId)
        .toList();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            color: AppColors.darkGreen,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: <Widget>[
                const Icon(Icons.water_drop_rounded,
                    color: AppColors.leafGreen, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    settings.t('wd_table_title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  message,
                  style: const TextStyle(fontSize: 16, height: 1.35),
                ),
                if (action != null) ...<Widget>[
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: action),
                ],
                const SizedBox(height: 14),
                Text(
                  settings.t('wd_find_your_crop'),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 10),
                for (final WeedicideAdvice row in rows)
                  _CropRow(row: row, settings: settings),
                const SizedBox(height: 14),
                _SafetyBlock(settings: settings),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One crop in the table: the crop, the chemical, and the two numbers a
/// farmer measures with.
class _CropRow extends StatelessWidget {
  const _CropRow({required this.row, required this.settings});

  final WeedicideAdvice row;
  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E2DA)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            settings.t(row.cropNameKey),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.darkGreen,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            row.product,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${settings.t('wd_dose_acre')}: ${row.dosePerAcre}'
            '    ·    '
            '${settings.t('wd_dose_tank')}: ${row.dosePerTank}',
            style: const TextStyle(
              fontSize: 14,
              height: 1.35,
              color: AppColors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

/// Green confirmation strip on the saved screen. Green, not a snackbar:
/// a snackbar vanishes after a few seconds, and this screen is meant to be
/// read at a farmer's pace while they look at the dose.
class _SavedBanner extends StatelessWidget {
  const _SavedBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEDF7E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.leafGreenDim),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          const Icon(Icons.check_circle_rounded,
              color: AppColors.leafGreenDim, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 17,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: AppColors.darkGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
