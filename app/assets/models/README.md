# Model assets

Drop the two files produced by `notebooks/train_mhweed16.ipynb` here:

- `weed_model.tflite` - YOLO11n trained on MH-Weed16, exported float32 at
  640x640 (`yolo export format=tflite imgsz=640 int8=False`), about 10 MB
- `labels.txt` - one class id per line, in the model's output order

Every id in `labels.txt` must exist in `WeedSpecies.allIds`
(lib/models/weed_species.dart), and the order must match
`WeedSpecies.modelClasses`. `TfliteWeedDetector.load()` checks the first and
throws rather than mislabelling photos; `flutter test` checks the second.

Export float32, not int8. int8 halves the size but needs the output
dequantised with the tensor scale and zero-point, which is one more thing to
get silently wrong on a phone in a field.

With no model here the app still works: `main.dart` falls back to
`PlaceholderWeedDetector`, the Scan screen says so in an amber banner, and
photos are still captured and labelled. Collecting training data does not
depend on having a model.

This folder is listed as an asset directory in pubspec.yaml, so it must not
be empty - that is the only reason this file exists.
