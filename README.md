# MotionSpeak

Custom hand-gesture recognition for Apple Watch (SE 3 / watchOS 26+, built against the
conservative watchOS 10+ API surface — see [API notes](#api-notes)).

Three tabs on the watch:

- **Record** — collect labeled motion clips (`knock_knock`, `wrist_roll`, `air_c`, `noise`)
  as CSVs and auto-ship them to the iPhone over WatchConnectivity.
- **Live** — run an extended runtime session with a 50 Hz motion pipeline: energy trigger →
  1.5 s window → Core ML classifier (or a rule-based double-knock detector until you train one).
- **Settings** — tune the energy threshold, confidence threshold, and cooldown; delete
  recordings; see pending transfers.

The iOS companion is a single screen that lists received CSVs and exports them via the
share sheet. **All motion/inference code lives in the watchOS target only.**

## Project layout

```
project.yml                  XcodeGen manifest (generates MotionSpeak.xcodeproj)
MotionSpeakWatch/            watchOS app (com.parth.motionspeak.watchkitapp)
  MotionSpeakApp.swift       SwiftUI App + 3-tab TabView
  Models/GestureLabel.swift  Gesture enum (extend here)
  Motion/                    MotionCapture, RingBuffer, EnergyTrigger, GestureClassifier, MotionSample
  Record/RecordController.swift
  Live/LiveSessionController.swift   WKExtendedRuntimeSession + detection pipeline
  Storage/CSVWriter.swift
  Connectivity/ConnectivityManager.swift
  Actions/                   ActionDispatcher protocol + LogGestureIntent (App Intents)
  Settings/AppSettings.swift
  Views/                     RecordView, LiveView, SettingsView
MotionSpeakiOS/              iOS companion (com.parth.motionspeak) — WatchConnectivity receiver only
MotionSpeakWatchTests/       Unit tests: RingBuffer, EnergyTrigger, knock detector
```

## Xcode setup

### 1. Generate the project

The repo ships an [XcodeGen](https://github.com/yonaskolb/XcodeGen) manifest instead of a
checked-in `.xcodeproj` (no merge conflicts, deterministic target membership):

```bash
brew install xcodegen
cd MotionSpeaker
xcodegen generate
open MotionSpeak.xcodeproj
```

If you prefer to build the project by hand in Xcode instead: create a new **watchOS App**
(SwiftUI lifecycle, "Watch App with New Companion iOS App"), set the bundle IDs below, add
the source folders to the matching targets, and copy the Info.plist keys out of `project.yml`.
Double-check target membership: nothing under `MotionSpeakWatch/` may be a member of the
iOS target (it uses watchOS-only APIs like `WKExtendedRuntimeSession`).

### 2. Capabilities (required)

On the **MotionSpeakWatch** target → *Signing & Capabilities*:

- Add **Background Modes** and check **Self Care**. This is what authorizes the
  `WKExtendedRuntimeSession` used by the Live tab (session type is configured as a
  self-care/mindfulness-style session). XcodeGen already writes the matching
  `WKBackgroundModes = [self-care]` Info.plist key; the capability checkbox keeps the
  entitlement and plist in sync if you edit signing later.

No HealthKit or motion-permission entitlements are needed — `CMMotionManager.deviceMotion`
does not require user authorization on watchOS (an `NSMotionUsageDescription` is included
anyway for forward compatibility).

### 3. Signing for a physical Watch SE 3

1. Set your team in both app targets (or set `DEVELOPMENT_TEAM` in `project.yml` and regenerate).
2. Bundle IDs must stay paired: iOS `com.parth.motionspeak`, watch
   `com.parth.motionspeak.watchkitapp` (the watch Info.plist's
   `WKCompanionAppBundleIdentifier` points at the iOS ID).
3. Pair the watch with an iPhone that's in developer mode, enable **Developer Mode** on the
   watch itself (Settings → Privacy & Security), and trust the developer certificate on both.
4. Select the *MotionSpeakWatch* scheme → your watch as run destination → Run. The first
   deploy over Wi-Fi is slow; keep the watch on its charger.

### 4. Tests

Run the *MotionSpeakWatch* scheme's tests (⌘U) on a watchOS simulator. The tests cover the
ring buffer, energy trigger, and the rule-based double-knock detector with synthetic signals.

## Collecting training data

1. On the watch, open the **Record** tab, pick a gesture, tap **Record**. After a 3-2-1
   haptic countdown, gestures record exactly **2.0 s**; the `noise` label records until you
   tap **Stop** (do several long noise sessions: typing, walking, drinking coffee, driving).
2. Each clip is saved as `label_yyyyMMdd_HHmmss.csv` in the watch app's Documents directory
   and auto-transferred to the iPhone (queued if the phone is unreachable — check pending
   count in Settings).
3. On the iPhone, open MotionSpeak and use **Share All** to AirDrop/export the CSVs to your Mac.
4. Aim for **30+ clips per gesture** from multiple arm positions, and at least 10 minutes of noise.

### CSV format

Header: `timestamp,accel_x,accel_y,accel_z,rot_x,rot_y,rot_z,quat_w,quat_x,quat_y,quat_z,label`

That's 11 numeric columns (timestamp + 3 user-acceleration + 3 rotation-rate + 4 attitude
quaternion) plus the label column. Acceleration is in g, rotation in rad/s, sampled at 50 Hz.

## Training with Create ML (Activity Classifier)

1. On your Mac, sort the CSVs into one folder per label:

   ```
   TrainingData/
     knock_knock/  knock_knock_20260701_101502.csv ...
     wrist_roll/   ...
     air_c/        ...
     noise/        ...
   ```

2. Open **Create ML** → New Document → **Activity Classification**.
3. Training Data: point at `TrainingData/` (folder names become labels).
4. **Features**: select exactly the 10 motion columns —
   `accel_x, accel_y, accel_z, rot_x, rot_y, rot_z, quat_w, quat_x, quat_y, quat_z`.
   Do **not** include `timestamp` or `label` as features.
5. **Sample Rate**: `50` Hz.
6. **Prediction Window Size**: `75` samples (= 1.5 s, matching the live pipeline's window).
7. Train, check the confusion matrix (noise vs. gestures matters most), then export the model.

## Dropping in the trained model

1. Name the exported file exactly **`GestureClassifier.mlmodel`**.
2. Drag it into Xcode under `MotionSpeakWatch/` with target membership **MotionSpeakWatch
   only** (with XcodeGen: drop the file in the `MotionSpeakWatch/` folder and re-run
   `xcodegen generate`).
3. That's it — at runtime the Live tab probes the bundle for the compiled model. If found,
   it classifies all gestures with the model (predictions ≤ the confidence threshold, default
   0.85, and all `noise` predictions are ignored). If absent, it falls back to the built-in
   rule-based detector, which recognizes **knock_knock only** (two >1.5 g acceleration peaks
   200–500 ms apart), so the app is fully testable before training.

The Core ML wrapper expects the interface Create ML generates for activity classifiers:
one `MLMultiArray` input per feature column (named after the CSV columns), a `stateIn`
array (fed zeros each window), and `label` / `labelProbability` outputs.

## Live pipeline details

- 50 Hz device motion → fixed 150-sample (3 s) ring buffer (preallocated circular array of
  structs; constant memory).
- Energy trigger: variance of user-acceleration magnitude over a sliding 100 ms window;
  fires above the threshold (default 0.05 g², tunable in Settings).
- On trigger, the pipeline waits until 1.0 s of post-trigger samples has arrived, then
  classifies the 75-sample window around the trigger (0.5 s before / 1.0 s after).
- Debounce: 1.2 s cooldown after any accepted detection (tunable).
- Haptics: knock_knock = `.notification`, wrist_roll = `.directionUp`, air_c = `.success`.
- Detections feed the `ActionDispatcher` protocol (v1: log + haptic) and donate the
  `LogGestureIntent` App Intent, so gestures can already trigger Shortcuts; per-gesture
  intents plug into the same seam later.

## API notes

- Written for watchOS 26 / Xcode 26 but restricted to the **watchOS 10+ API surface**
  (`WKExtendedRuntimeSession`, `CMMotionManager.deviceMotion`, `WCSession.transferFile`,
  AppIntents, SwiftUI `TabView` with `.verticalPage` style) — nothing here depends on
  newer-OS-only API, so behavior is predictable across SDK revisions.
- Motion updates are delivered on a dedicated serial `OperationQueue` (never the main
  queue); UI state is marshaled back to the main actor.
- `deviceMotionUpdateInterval` is exactly `1.0 / 50.0`; the app never requests 100 Hz.
- Motion data is only ever written to CSV files on disk — `UserDefaults`/`@AppStorage` is
  used solely for the three scalar tuning settings.
- Extended runtime sessions end when the app leaves the foreground or the system reclaims
  time; the Live tab surfaces `didStart` / `willExpire` / `didInvalidate` state and stops
  motion updates cleanly on invalidation.
- The spec's "13 columns" is realized as the 11 numeric columns listed above + label; the
  enumerated fields (3 accel + 3 rotation + 4 quaternion + timestamp) total 11.
