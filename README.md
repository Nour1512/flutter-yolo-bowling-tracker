# RC Bowling Flutter App

## Project structure
```
rc_bowling_app/
├── lib/
│   ├── main.dart           — app entry
│   ├── bowling_page.dart   — camera + isolate + UI
│   ├── detector.dart       — TFLite inference isolate
│   ├── tracker.dart        — car trail + pin fall order
│   └── overlay_painter.dart — draws boxes/trail/score
├── assets/
│   └── model.tflite        ← PUT YOUR MODEL HERE
└── pubspec.yaml
```

## Setup steps

### 1. Get your model.tflite
Run the quantize_export.ipynb Colab notebook after training.
Download model.tflite and place it in: assets/model.tflite

### 2. Install Flutter dependencies
```bash
flutter pub get
```

### 3. Android permissions
In android/app/src/main/AndroidManifest.xml, add inside <manifest>:
```xml
<uses-permission android:name="android.permission.CAMERA"/>
<uses-feature android:name="android.hardware.camera" android:required="true"/>
```

### 4. iOS permissions
In ios/Runner/Info.plist, add:
```xml
<key>NSCameraUsageDescription</key>
<string>This app uses the camera to detect bowling pins in real time.</string>
```

### 5. Run
```bash
flutter run --release   # always use --release for real-time performance
```

## Class IDs (must match your model)
0 = ball
1 = car
2 = fallen pin
3 = standing pin

If your class order is different, update the constants in detector.dart and overlay_painter.dart.

## Performance tips
- Always run in --release mode (debug is 10x slower)
- Lower ResolutionPreset in bowling_page.dart to `low` if it stutters
- The detector runs in a background isolate so the camera UI never freezes
