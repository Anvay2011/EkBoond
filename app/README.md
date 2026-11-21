# Ek Boond — farmer companion app

Flutter app for Android. Companion to the Ek Boond precision weed sprayer.

Five things it does, matching the five buttons on the home grid:

| Tile | Screen | What it does |
|---|---|---|
| 文A | Language | Switch between English / हिन्दी / मराठी / తెలుగు / ಕನ್ನಡ, and turn on read-aloud |
| (i) | Guide | Five how-to topics (attach, clean nozzle, change valve, battery, safety) with written steps and a slot for a video |
| ☁̸ | Offline | Proof that nothing has left the phone: photo count, space used, and a plain statement that upload is not switched on |
| ⌖ | Scan & Upload | Camera → detect → confirm or correct → saved locally with its label, plus which weedicide to spray |
| ☏ | Customer Care | Call, WhatsApp or email the Ek Boond team |
| ⋯ | More | Crop, gallery, app info, reset |

Six buttons, not five: Customer Care was added to the home grid, so the grid
is 2×3 and the tiles are slightly wider than square. Worth eyeballing on a
small phone with a large system font — the grid scrolls rather than
overflowing, but a scroll on the home screen is a smell.

Everything works with no internet **except the three buttons on Customer
Care**, which need the phone network. That screen says so at the bottom.
Nothing is ever sent anywhere by the app itself.

> ### ⚠ Demo call mode is ON
>
> `CustomerCareScreen.demoCallMode` is currently `true`. "Call us" opens a
> screen that looks like a call — pulsing avatar, "Calling..." then
> "Ringing...", mute and speaker toggles, red end-call button — and **places
> no call**. It exists so the app demonstrates on a tablet or a SIM-less
> phone instead of showing a dead button.
>
> **Set it to `false` before any build a farmer will use.** A support button
> that only pretends to dial is worse than no button: someone with a broken
> sprayer would believe they had called and wait for a callback that never
> comes. One line, at the top of
> `lib/screens/customer_care_screen.dart`.
>
> Nothing on that screen claims the call connected — it stays on "Ringing..."
> and never starts a timer. WhatsApp and email are **not** faked, so on a
> phone with no network those two will visibly fail while the call appears
> to work.

---

## Build it on your Mac

This repo has `lib/`, `assets/`, `test/` and `pubspec.yaml` — the parts that
are actually the app. It does **not** have `android/`, because that folder is
generated and is specific to your Flutter version. Generate it:

```bash
cd ~/Desktop/Competitions/Stemmathon/ekboond_app

# 1. Generate the Android project around the existing lib/ and pubspec.yaml.
#    This will NOT overwrite your Dart code.
flutter create . --platforms=android --org com.ekboond

# 2. Pull the packages.
flutter pub get

# 3. Check it compiles and the content tests pass.
flutter analyze
flutter test

# 4. Plug the phone in (USB debugging on) and run.
flutter devices
flutter run
```

To produce an installable file instead:

```bash
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

### Android manifest

Already done in `android/app/src/main/AndroidManifest.xml`, which is checked
in despite what the note above says — no manual edit is needed:

- `android.permission.CAMERA`, with `uses-feature ... required="false"` so
  the app still installs on a phone with no camera.
- A `<queries>` block carrying the TTS and PROCESS_TEXT intents that
  `flutter_tts` needs, plus `tel:`, `mailto:` and `https:` for
  `url_launcher`. On Android 11+ those last three are what stop the Customer
  Care buttons failing with every app installed.

If you ever regenerate `android/` with `flutter create .`, that file is
overwritten and all of the above has to go back in.

If Gradle complains about `minSdkVersion`, set it to `21` in
`android/app/build.gradle.kts` (or `build.gradle`).

---

## Where the AI model goes

The detector is behind an interface — `WeedDetector` in
`lib/services/weed_detector.dart`. Today `PlaceholderWeedDetector` is wired
up: it returns a deterministic pseudo-random species with a capped
confidence, and reports `isRealModel == false`, so the Scan screen tells the
farmer honestly that the name is a placeholder. The photo is still saved and
is still useful training data.

To put a real model in:

1. Train on **MH-Weed16** (18,677 images, 16 weed species, Maharashtra
   soybean fields — the best Indian dataset that exists), optionally mixed
   with IndianPotatoWeeds, CottonWeeds and the sesame crop/weed set.
2. Export to TFLite, int8-quantised, and put it at
   `assets/models/weed_model.tflite` with `assets/models/labels.txt`
   (one class id per line, in output order).
   **Every id must exist in `WeedSpecies.allIds`.**
3. Add `tflite_flutter` and `image` to `pubspec.yaml`.
4. Fill in `TfliteWeedDetector.load()` and `.detect()`.
5. In `lib/main.dart`, change one line:
   `PlaceholderWeedDetector()` → `TfliteWeedDetector(...)`.

Nothing else moves. Every saved record stores `modelVersion`, so photos
collected during the placeholder era stay distinguishable from real-model
ones when you retrain.

There is **no** off-the-shelf model covering "thousands of Indian weeds" —
that dataset does not exist publicly. MH-Weed16's 16 species is the realistic
starting vocabulary.

---

---

## Which weedicide the app recommends

After the detector names a weed, the Scan screen shows what to spray —
`lib/models/weedicide.dart` plus `_WeedicideCard` in `scan_screen.dart`.

**It is keyed on the crop, not only on the weed, and that is the whole
point.** *Chenopodium album* is controlled by metsulfuron-methyl in wheat and
by imazethapyr in soybean, and metsulfuron sprayed on a soybean field kills
the soybean. A single recommendation per weed would be a crop-killing bug.
So the card has four states, all of them visible:

| State | What the farmer sees |
|---|---|
| Crop not set | The full crop-by-crop table, plus a button to the crop editor |
| Crop set, no reviewed entry for it | The full crop-by-crop table, headed "find the one closest to yours" |
| No reviewed entry for this weed | Same, stated plainly |
| Match | Product, dose per acre, per litre, per 15 L tank, water per acre, when to spray, and a red safety block |

A blank space would be read as "nothing to spray", so there is no silent
case — and neither of the two "cannot narrow it down" states sends the
farmer away empty-handed. They list every crop with its chemical instead.
"Ask your dealer" is useless to someone standing in a field with a weed in
their hand; but one recommendation with no crop behind it would be worse
than useless, because these chemicals are not interchangeable — metsulfuron
on soybean, or atrazine on cotton, kills the crop. So the farmer picks their
own row. The safety block still asks them to confirm against the label
before buying, which is a check on top of a real answer, not a substitute
for one.

The card is **hidden when the placeholder detector is running**. With no
trained model the species name is pseudo-random, and a chemical dose hung
off a pseudo-random name is worse than no dose. The existing "placeholder"
banner shows instead.

The crop field is free text, so matching is by alias — per *word*, never as
a bare substring. Substring matching shipped a real false positive in
development: "turmeric" contains "tur" (red gram) and "bottle gourd"
contains "urd" (black gram). Short aliases (3 characters) now need a whole
word; longer ones may match the start of one, which is what lets Kannada and
Telugu crop names survive their case endings. Where several aliases match,
the longest wins, so the answer never depends on declaration order.
`content_integrity_test.dart` locks all of this down.

### Review status — read before any field use

Doses are converted from CIB&RC-registered per-hectare label rates
(1 ha = 2.47 acre) and cross-checked against manufacturer label pages:

| Crop | Product | Dose/acre | Water/acre | Timing |
|---|---|---|---|---|
| Soybean | Imazethapyr 10% SL | 400 ml | 200 L | Early post-em., 15–20 DAS |
| Groundnut | Imazethapyr 10% SL | 400–600 ml | 200 L | Early post-em., 15–20 DAS |
| Urad / moong / arhar | Imazethapyr 10% SL | 400 ml | 200 L | Early post-em., 15–20 DAS |
| Wheat | Metsulfuron-methyl 20% WP | 8 g | 200 L | 25–35 DAS |
| Maize | Atrazine 50% WP | 400–800 g | 200 L | Pre-em., or early post-em. to 20 DAS |
| Sugarcane | Atrazine 50% WP | 800–1600 g | 200 L | Pre-em., within 3 days of planting |
| Potato | Metribuzin 70% WP | 300 g | 300–400 L | 3–4 days after planting |
| Cotton | Pendimethalin 30% EC | 1–1.5 L | 200 L | Pre-em., within 2 days of sowing |
| Onion | Pendimethalin 30% EC | 0.75–1 L | 250 L | Pre-em., 0–4 days after transplanting |
| Chilli | Pendimethalin 30% EC | 1 L | 200 L | Pre-em., 0–4 days after transplanting |
| Mustard | Pendimethalin 30% EC | 1 L | 200 L | Pre-em., within 2 days of sowing |
| Chickpea | Pendimethalin 30% EC | 1 L | 200 L | Pre-em., within 2 days of sowing |

The pendimethalin rows are **pre-emergence only** — they stop weed seed
germinating and do nothing to a weed that is already standing. The timing
string says that out loud, because a farmer who sprays a visible weed and
sees no effect will not trust the app again.

Two safety mechanisms sit on top of the table. Atrazine rows carry a note
that the soil must be moist and that light sandy soil can take crop damage —
and **atrazine is restricted in Kerala**, which nothing in the app enforces,
because nothing in the app knows where the phone is. Separately, an entry can
declare `cropExclusions`: "sweet potato" contains "potato" but metribuzin is
not registered for it, so that word blocks the potato row rather than
matching it. Exclusions are checked before aliases and always win.

**No agronomist has signed these off yet.** The figures are internally
consistent — dose per acre ÷ water per acre gives the per-litre figure, and
×15 gives the per-tank figure, which a test asserts — but internally
consistent is not the same as correct for a given field. Before a field
demo:

1. Have a qualified agronomist check every row against the current label.
2. Re-derive the per-litre figures for the water volume the Ek Boond module
   actually delivers. The table assumes a 200 L/acre knapsack broadcast; a
   spot sprayer that only wets detected weeds puts out far less, and the
   *concentration* is what carries over, not the per-acre total.
3. Get the `wd_*` strings in Hindi, Marathi, Telugu and Kannada checked by
   someone who has read the label — not only by a native speaker.

Only *Chenopodium album* is covered, across twelve crops. Adding a species
means adding rows to
`WeedicideAdvice.all` with the crop it is registered for; the tests will
reject a row whose weed id, string keys or dose arithmetic do not line up.

## Where the photos go

`getApplicationDocumentsDirectory()/scans/`, as plain JPEGs plus an
`index.json` listing their labels. Deliberately not a database: the dataset
can be pulled off a phone, or recovered from a broken app, with a file
browser and nothing else.

Each record keeps both the model's guess **and** the farmer's answer. The
rows where those disagree are the most valuable training data in the set.

---

## Known gaps

- **Translations are a first pass.** Hindi, Marathi, Telugu and Kannada
  strings in `lib/l10n/` need a native speaker before any field demo.
  Agricultural terms (nozzle, valve, knapsack) vary a lot by region.
  `flutter test` checks that no key is missing and that no script has bled
  into another, but it cannot check that the wording is right.
- **Kannada weed names need a Karnataka agronomist.** Of the 16 in
  `weed_species.dart`, only ಜೇಕು (nutsedge), ಗರಿಕೆ (Bermuda grass),
  ಕಾಂಗ್ರೆಸ್ ಕಳೆ (parthenium), ಶಂಖಪುಷ್ಪ (*Clitoria*) and ಬ್ರಹ್ಮದಂಡಿ
  (*Argemone*) are solidly attested names. The rest are descriptive
  placeholders — understandable, but not necessarily what a farmer in
  Karnataka says.
- **The weedicide table is not agronomist-reviewed.** See the section below
  before any field use.
- **Guide step content is written to the shape of the product, not measured
  against the real hardware.** Someone who has assembled the module needs to
  correct the steps and the specifics.
- **No guide videos yet.** The screen detects their absence and says so.
- **No upload.** The `uploaded` flag and `pendingUpload` getter are the hooks
  for it; the Offline screen states plainly that it is off.
- **No weed-benefit / ecological flagging.** Removed from scope as requested.
- **Customer Care has no in-app ticket or callback.** Three buttons and a
  copyable number; nothing is logged, so an unanswered call leaves no trace.
- **Demo call mode ships as `true`.** See the warning above. This is the
  single most important line to flip before a field build, and nothing in
  the app or the tests will catch it for you — a test cannot tell a demo
  from a lie.
- **The WhatsApp button assumes the support number has WhatsApp.** `wa.me`
  opens a chat for any number, so if it does not, the farmer lands on an
  empty conversation. Remove that block from `customer_care_screen.dart` if
  the line is voice-only.
