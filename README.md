# SignSpell: On-Device ASL Fingerspelling Recognition

![Flutter](https://img.shields.io/badge/Flutter-Dart%203.10%2B-02569B?logo=flutter)
![Platform](https://img.shields.io/badge/Platform-Android%207.0%2B-3DDC84?logo=android)
![Inference](https://img.shields.io/badge/Inference-TensorFlow%20Lite-FF6F00?logo=tensorflow)
![Runs](https://img.shields.io/badge/Runs-100%25%20offline-34D399)

SignSpell is a Flutter app that recognizes **American Sign Language (ASL) fingerspelling letters** from the phone camera and turns them into **text and speech** in real time. Everything runs on the device: no internet connection is needed and no image or text ever leaves the phone.

> **Current scope:** static letters **A to Y (without J)**. The motion letters J and Z, the numbers 0 to 10, and full words or sentences are planned but not supported yet. See [Limitations](#limitations) and [Roadmap](#roadmap).

---

## Screenshots

| Main screen | Letter detected | Typed text |
|---|---|---|
| <img src="assets/screenshots/1.jpeg" width="180"> | <img src="assets/screenshots/2.jpeg" width="180"> | <img src="assets/screenshots/3.jpeg" width="180"> |

<!-- Put your screenshots in docs/screenshots/ with the file names above. -->

---

## Features

- **Live camera** with a state-colored border (green = confident, amber = unsure, grey = no hand, red = error)
- **On-device hand tracking** with 21 landmarks per hand
- **Letter classifier** running with TensorFlow Lite, showing the letter and a confidence bar
- **Hold to type:** keep a sign steady for about one second and the letter is added to the text (a progress ring shows the hold)
- **Text tools:** Space, Delete, Clear
- **Text-to-speech:** read the composed text aloud
- **Settings panel:** compare six input configurations live and pick the one that works best on your phone
- **Private by design:** works in airplane mode, requires only the camera permission

---

## How it works

```
Camera frame
   -> Hand detection (21 landmarks, x/y/z)
   -> Feature preparation (mirror, wrist-relative, scale) = 63 values
   -> TFLite classifier (letter + confidence)
   -> Stabilization (confidence >= 0.80, majority vote of last 5)
   -> Hold for 1000 ms -> letter is added to the text
```

| Stage | Detail |
|---|---|
| Hand tracking | `hand_detection` package (MediaPipe-derived models, on device) |
| Classifier | Small feed-forward network on landmarks, converted from Keras to TFLite |
| Input | 21 landmarks x (x, y, z) = 63 floats |
| Output | Probability for each of the 24 letters |
| Stabilization | Confidence threshold 0.80, vote over 5 predictions, 1 s hold, one letter per hold |

The classifier comes from [`AmimulBmeIU/asl-alphabet-classifier`](https://huggingface.co/AmimulBmeIU/asl-alphabet-classifier) on Hugging Face (see [Acknowledgments](#acknowledgments)). Its author reports 94.15% validation accuracy on their own data. Accuracy on a phone camera can differ, so please test it on your device.

---

## Project structure

```
.
├── lib/
│   ├── main.dart              # app logic: camera, hand detection, classifier, voting
│   └── ui.dart                # shared UI widgets and theme
├── assets/
│   ├── asl_letters.tflite     # letter classifier
│   ├── labels.json            # class labels
│   └── hand_detection/models/ # hand models (from hand_detection:download_models)
├── tools/
│   └── convert_model.py       # converts the Keras model to TFLite (run in Google Colab)
├── android/                   # Android project and permissions
├── pubspec.yaml
└── README.md
```

> Optional files, if you included them in the repository: `lib/main_server.dart` and `server/server.py` (a laptop-server variant that sends camera frames to a Python backend).

---

## Getting started

### Requirements

- Flutter SDK (recent version, Dart 3.10 or newer) and Android Studio with the Android SDK
- An Android phone (Android 7.0 / API 24 or newer) with USB debugging enabled
- A real device is recommended: camera and ML performance cannot be judged on an emulator

### 1. Clone and install packages

```bash
git clone https://github.com/<your-username>/<your-repo>.git
cd <your-repo>
flutter pub get
```

### 2. Prepare the model files

If `assets/asl_letters.tflite` and `assets/labels.json` are already in the repository, skip to step 3.

Otherwise, convert the classifier in **Google Colab**:

```python
!pip install -q huggingface_hub
# then paste and run tools/convert_model.py
```

It downloads the Keras model, converts it to TFLite, checks that the output matches the original, and gives you `asl_letters.tflite` and `labels.json`. Put both files in the `assets/` folder.

### 3. Bundle the hand-detection models

```bash
dart run hand_detection:download_models
```

This downloads the hand models and adds them to `pubspec.yaml`.

### 4. Check `pubspec.yaml`

The `flutter:` section must list all assets:

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/hand_detection/models/
    - assets/asl_letters.tflite
    - assets/labels.json
```

### 5. Android settings

- In `android/app/build.gradle(.kts)`, set `minSdk` to **24** or higher.
- In `android/app/src/main/AndroidManifest.xml`, add above `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA"/>
```

### 6. Run

```bash
flutter devices
flutter run --release
```

Use `--release`: debug builds are far too slow for real-time camera processing. The first build takes a long time because it compiles native computer-vision libraries.

### Build an APK

```bash
flutter build apk --release
```

The file is created at `build/app/outputs/flutter-apk/app-release.apk`.

---

## Usage

1. Open the app and allow camera access.
2. Hold **one hand** in front of the front camera, palm facing the camera, with the whole hand in the frame.
3. Form an ASL letter. The badge shows the detected letter and the confidence bar.
4. Keep the sign steady until the ring around the badge fills. The letter is typed and the phone vibrates briefly.
5. To type the same letter twice, change the sign or lower the hand briefly between letters.
6. Use **Space**, **Delete**, **Clear**, and **Speak** below the text.

**Tips for better accuracy:** plain background, good frontal light, hand fairly close to the camera, one hand only.

### If the letters are wrong

The classifier's documentation does not say exactly how its landmarks were normalized, so the app supports several input settings. Tap the **settings** button (top right) and look at the six live predictions while you hold a known sign. Tap the setting that shows the correct letter. The **Ignore depth (z)** switch can also help.

---

## Configuration

These constants are at the top of `lib/main.dart`:

| Constant | Default | Meaning |
|---|---|---|
| `kThreshold` | `0.80` | Minimum confidence to accept a letter |
| `kHoldMs` | `1000` | How long a sign must be held before it is typed |
| `kCfgs` | 6 entries | Input modes (0 raw, 1 wrist-relative, 2 wrist-relative and scaled) with and without mirroring |

---

## Limitations

- Recognizes only **A to Y without J**. J and Z need hand motion, so a single-frame classifier cannot recognize them.
- **Numbers 0 to 10** are not supported yet.
- Letters with similar hand shapes (for example A, E, M, N, S, T and U, V, R, K) can be confused.
- Accuracy depends on lighting, distance, background, and hand size.
- One hand only. Left-hand signing has not been evaluated.
- Fingerspelling is only a small part of ASL. This app is **not** a general sign language translator.
- Tested on Android only. The libraries support iOS 15+, but iOS has not been verified.

---

## Roadmap

- [ ] Motion letters J and Z with a sequence model over landmark frames
- [ ] Numbers 0 to 10 in a separate mode
- [ ] Words and sentences: spelling correction, suggestions, word-level signs
- [ ] Collect training samples with the phone camera and fine-tune the model
- [ ] Left-hand and two-hand support
- [ ] iOS verification and accessibility options

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Build fails with `Could not close incremental caches ... different roots` | Your project and the Flutter package cache are on different drives. Add `kotlin.incremental=false` to `android/gradle.properties`, delete the failed `build/<plugin>` folders, and run again (or move the project to the same drive as the pub cache). |
| `Unable to load asset` for the model | Check the asset list in `pubspec.yaml`, then run `flutter clean` and `flutter run --release`. |
| Phone not listed by `flutter devices` | Reconnect the USB cable, set USB mode to File transfer, accept the debugging prompt, or run `adb kill-server`. |
| App is slow or laggy | Use a release build (`--release`). |
| Predictions are poor but the model works on a laptop | Open the settings panel and select the input configuration that shows correct letters. |

---

## Acknowledgments

- Letter classifier: [AmimulBmeIU/asl-alphabet-classifier](https://huggingface.co/AmimulBmeIU/asl-alphabet-classifier) (Hugging Face)
- Hand tracking: the [`hand_detection`](https://pub.dev/packages/hand_detection) Flutter package (based on MediaPipe hand models)
- TFLite runtime: [`flutter_litert`](https://pub.dev/packages/flutter_litert)
- Plugins: [`camera`](https://pub.dev/packages/camera), [`flutter_tts`](https://pub.dev/packages/flutter_tts)

Please check each model's and package's license before redistributing the app.

---

