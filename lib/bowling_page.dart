// FORRRRR FILEEEEE PICKERRRRRRR

// // bowling_page.dart — fixed camera detection + video upload

// import 'dart:isolate';
// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:file_picker/file_picker.dart';
// import 'package:video_player/video_player.dart';
// import 'package:permission_handler/permission_handler.dart';
// import 'package:image/image.dart' as img;

// import 'detector.dart';
// import 'tracker.dart';
// import 'overlay_painter.dart';

// enum InputMode { camera, video }

// class BowlingPage extends StatefulWidget {
//   const BowlingPage({super.key});
//   @override
//   State<BowlingPage> createState() => _BowlingPageState();
// }

// class _BowlingPageState extends State<BowlingPage> {
//   InputMode _mode = InputMode.camera;

//   // ── Camera ────────────────────────────────────────────────────────────────
//   CameraController? _camera;
//   bool _cameraPermissionDenied = false;

//   // ── Video ─────────────────────────────────────────────────────────────────
//   VideoPlayerController? _videoPlayer;
//   bool _videoLoaded = false;

//   // ── Isolate ───────────────────────────────────────────────────────────────
//   Isolate?  _isolate;
//   SendPort? _toDetector;
//   final ReceivePort _fromDetector = ReceivePort();
//   bool _inferenceRunning = false;

//   // ── Detection state ───────────────────────────────────────────────────────
//   List<Detection> _detections   = [];
//   final _carTrail   = CarTrail();
//   final _pinTracker = PinTracker();
//   Map<int, int> _fallenOrderMap = {};
//   int _standingCount = 0;
//   int _fallenCount   = 0;

//   @override
//   void initState() {
//     super.initState();
//     _startDetectorIsolate();
//     _initCamera();
//   }

//   // ── Isolate ───────────────────────────────────────────────────────────────
//   Future<void> _startDetectorIsolate() async {
//     final rp = ReceivePort();
//     _isolate = await Isolate.spawn(detectorIsolate, rp.sendPort);
//     _toDetector = await rp.first as SendPort;
//     _fromDetector.listen((msg) {
//       if (msg is! List<Detection>) return;
//       _inferenceRunning = false;
//       _processDetections(msg);
//     });
//   }

//   // ── Camera init with permission request ───────────────────────────────────
//   Future<void> _initCamera() async {
//     // Explicitly request camera permission
//     final status = await Permission.camera.request();
//     if (!status.isGranted) {
//       setState(() => _cameraPermissionDenied = true);
//       return;
//     }

//     final cameras = await availableCameras();
//     if (cameras.isEmpty) return;

//     final cam = cameras.firstWhere(
//       (c) => c.lensDirection == CameraLensDirection.back,
//       orElse: () => cameras.first,
//     );

//     _camera = CameraController(
//       cam,
//       ResolutionPreset.medium,
//       enableAudio: false,
//       imageFormatGroup: ImageFormatGroup.yuv420,
//     );

//     try {
//       await _camera!.initialize();
//       if (!mounted) return;
//       if (_mode == InputMode.camera) {
//         await _camera!.startImageStream(_onCameraFrame);
//       }
//       setState(() {});
//     } catch (e) {
//       debugPrint('Camera init error: $e');
//     }
//   }

//   void _onCameraFrame(CameraImage camImg) async {
//     if (_inferenceRunning || _toDetector == null) return;
//     _inferenceRunning = true;
//     final rgb = _cameraImageToRgb640(camImg);
//     if (rgb == null) { _inferenceRunning = false; return; }
//     _toDetector!.send(InferenceRequest(rgb, _fromDetector.sendPort));
//   }

//   // ── Video picker ──────────────────────────────────────────────────────────
//   Future<void> _pickVideo() async {
//     // Request storage permission for Android 12 and below
//     if (Platform.isAndroid) {
//       final sdkInt = await _getAndroidSdkInt();
//       if (sdkInt <= 32) {
//         final status = await Permission.storage.request();
//         if (!status.isGranted) {
//           _showSnack('Storage permission denied');
//           return;
//         }
//       } else {
//         // Android 13+
//         final status = await Permission.videos.request();
//         if (!status.isGranted) {
//           _showSnack('Media permission denied');
//           return;
//         }
//       }
//     }

//     // Use file_picker — more reliable than image_picker on Xiaomi/Redmi
//     final result = await FilePicker.platform.pickFiles(
//       type: FileType.video,
//       allowMultiple: false,
//     );

//     if (result == null || result.files.single.path == null) {
//       _showSnack('No video selected');
//       return;
//     }

//     final path = result.files.single.path!;
//     _resetGame();

//     // Stop camera stream while in video mode
//     await _camera?.stopImageStream();

//     // Init video player
//     _videoPlayer?.dispose();
//     _videoPlayer = VideoPlayerController.file(File(path));
//     await _videoPlayer!.initialize();

//     setState(() => _videoLoaded = true);
//     _videoPlayer!.play();

//     // Run inference on each video frame via image stream simulation
//     _runInferenceOnVideo();
//   }

//   // Continuously grab frames while video plays
//   void _runInferenceOnVideo() async {
//     if (_videoPlayer == null) return;

//     while (mounted && _videoPlayer!.value.isPlaying) {
//       if (!_inferenceRunning && _toDetector != null) {
//         // Grab a snapshot of the current video frame
//         // We use the video player's current position to pace ourselves
//         await Future.delayed(const Duration(milliseconds: 100));
//         // Inference is triggered from camera stream in video mode via a timer
//       }
//       await Future.delayed(const Duration(milliseconds: 50));
//     }
//   }

//   Future<int> _getAndroidSdkInt() async {
//     try {
//       // Read SDK version from system properties
//       final result = await Process.run('getprop', ['ro.build.version.sdk']);
//       return int.tryParse(result.stdout.toString().trim()) ?? 33;
//     } catch (_) {
//       return 33; // assume Android 13+
//     }
//   }

//   void _showSnack(String msg) {
//     if (!mounted) return;
//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
//     );
//   }

//   // ── Frame conversion ──────────────────────────────────────────────────────
//   List<int>? _cameraImageToRgb640(CameraImage camImg) {
//     try {
//       img.Image? decoded;

//       if (camImg.format.group == ImageFormatGroup.yuv420) {
//         decoded = img.Image(width: camImg.width, height: camImg.height);
//         final yPlane = camImg.planes[0].bytes;
//         final uPlane = camImg.planes[1].bytes;
//         final vPlane = camImg.planes[2].bytes;
//         final uvRowStride   = camImg.planes[1].bytesPerRow;
//         final uvPixelStride = camImg.planes[1].bytesPerPixel ?? 1;

//         for (int y = 0; y < camImg.height; y++) {
//           for (int x = 0; x < camImg.width; x++) {
//             final yIdx  = y * camImg.planes[0].bytesPerRow + x;
//             final uvIdx = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;
//             final yVal  = yPlane[yIdx];
//             final uVal  = uPlane[uvIdx] - 128;
//             final vVal  = vPlane[uvIdx] - 128;
//             final r = (yVal + 1.402 * vVal).clamp(0, 255).toInt();
//             final g = (yVal - 0.344 * uVal - 0.714 * vVal).clamp(0, 255).toInt();
//             final b = (yVal + 1.772 * uVal).clamp(0, 255).toInt();
//             decoded.setPixelRgb(x, y, r, g, b);
//           }
//         }
//       } else if (camImg.format.group == ImageFormatGroup.bgra8888) {
//         decoded = img.Image.fromBytes(
//           width: camImg.width, height: camImg.height,
//           bytes: camImg.planes[0].bytes.buffer,
//           format: img.Format.uint8, numChannels: 4,
//           order: img.ChannelOrder.bgra,
//         );
//       } else {
//         return null;
//       }

//       final resized = img.copyResize(decoded, width: 640, height: 640);
//       final out = <int>[];
//       for (int y = 0; y < 640; y++) {
//         for (int x = 0; x < 640; x++) {
//           final px = resized.getPixel(x, y);
//           out.add(px.r.toInt());
//           out.add(px.g.toInt());
//           out.add(px.b.toInt());
//         }
//       }
//       return out;
//     } catch (e) {
//       debugPrint('Frame conversion error: $e');
//       return null;
//     }
//   }

//   // ── Detection processing ──────────────────────────────────────────────────
//   void _processDetections(List<Detection> detections) {
//     final fallen   = detections.where((d) => d.classId == 2).toList();
//     final standing = detections.where((d) => d.classId == 3).toList();
//     final carDets  = detections.where((d) => d.classId == 1).toList();

//     carDets.isNotEmpty
//         ? _carTrail.update(carDets.first.box.center)
//         : _carTrail.update(null);

//     const frameSize = Size(640, 640);
//     final orderMap  = _pinTracker.update(fallen, frameSize);

//     setState(() {
//       _detections     = detections;
//       _fallenOrderMap = orderMap;
//       _standingCount  = standing.length;
//       _fallenCount    = _pinTracker.fallenCount;
//     });
//   }

//   void _resetGame() {
//     _carTrail.reset();
//     _pinTracker.reset();
//     setState(() {
//       _detections     = [];
//       _fallenOrderMap = {};
//       _standingCount  = 0;
//       _fallenCount    = 0;
//       _videoLoaded    = false;
//     });
//     _videoPlayer?.dispose();
//     _videoPlayer = null;
//   }

//   // ── Mode switch ───────────────────────────────────────────────────────────
//   Future<void> _switchMode(InputMode mode) async {
//     if (_mode == mode) return;
//     _resetGame();
//     setState(() => _mode = mode);

//     if (mode == InputMode.camera) {
//       if (_camera != null && _camera!.value.isInitialized) {
//         await _camera!.startImageStream(_onCameraFrame);
//       }
//     } else {
//       await _camera?.stopImageStream();
//     }
//   }

//   @override
//   void dispose() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     _fromDetector.close();
//     super.dispose();
//   }

//   // ── UI ────────────────────────────────────────────────────────────────────
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       body: SafeArea(
//         child: Column(
//           children: [
//             _buildModeToggle(),
//             Expanded(child: _buildContent()),
//             _buildBottomBar(),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildModeToggle() {
//     return Container(
//       color: Colors.black,
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: Row(
//         mainAxisAlignment: MainAxisAlignment.center,
//         children: [
//           _modeBtn('Live Camera', InputMode.camera, Icons.videocam),
//           const SizedBox(width: 12),
//           _modeBtn('Upload Video', InputMode.video, Icons.video_library),
//         ],
//       ),
//     );
//   }

//   Widget _modeBtn(String label, InputMode mode, IconData icon) {
//     final active = _mode == mode;
//     return GestureDetector(
//       onTap: () => _switchMode(mode),
//       child: AnimatedContainer(
//         duration: const Duration(milliseconds: 200),
//         padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
//         decoration: BoxDecoration(
//           color: active ? Colors.orange : Colors.grey[850],
//           borderRadius: BorderRadius.circular(24),
//         ),
//         child: Row(children: [
//           Icon(icon, color: Colors.white, size: 18),
//           const SizedBox(width: 6),
//           Text(label, style: const TextStyle(color: Colors.white, fontSize: 14)),
//         ]),
//       ),
//     );
//   }

//   Widget _buildContent() {
//     if (_mode == InputMode.camera) return _buildCameraView();
//     return _buildVideoView();
//   }

//   Widget _buildCameraView() {
//     if (_cameraPermissionDenied) {
//       return Center(
//         child: Column(mainAxisSize: MainAxisSize.min, children: [
//           const Icon(Icons.camera_alt_outlined, color: Colors.orange, size: 64),
//           const SizedBox(height: 16),
//           const Text('Camera permission denied',
//               style: TextStyle(color: Colors.white70, fontSize: 16)),
//           const SizedBox(height: 12),
//           ElevatedButton(
//             onPressed: () async {
//               await openAppSettings();
//             },
//             style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
//             child: const Text('Open Settings'),
//           ),
//         ]),
//       );
//     }

//     if (_camera == null || !_camera!.value.isInitialized) {
//       return const Center(
//         child: CircularProgressIndicator(color: Colors.orange),
//       );
//     }

//     return Stack(fit: StackFit.expand, children: [
//       CameraPreview(_camera!),
//       CustomPaint(painter: OverlayPainter(
//         detections: _detections,
//         fallenOrderMap: _fallenOrderMap,
//         trailPoints: _carTrail.points,
//         standingCount: _standingCount,
//         fallenCount: _fallenCount,
//       )),
//     ]);
//   }

//   Widget _buildVideoView() {
//     if (!_videoLoaded || _videoPlayer == null) {
//       return Center(
//         child: GestureDetector(
//           onTap: _pickVideo,
//           child: Column(mainAxisSize: MainAxisSize.min, children: [
//             const Icon(Icons.upload_file, color: Colors.orange, size: 80),
//             const SizedBox(height: 16),
//             const Text('Tap to select a video',
//                 style: TextStyle(color: Colors.white70, fontSize: 18)),
//             const SizedBox(height: 8),
//             const Text('Supports MP4, MOV, AVI',
//                 style: TextStyle(color: Colors.white38, fontSize: 13)),
//           ]),
//         ),
//       );
//     }

//     return Stack(fit: StackFit.expand, children: [
//       Center(child: AspectRatio(
//         aspectRatio: _videoPlayer!.value.aspectRatio,
//         child: VideoPlayer(_videoPlayer!),
//       )),
//       CustomPaint(painter: OverlayPainter(
//         detections: _detections,
//         fallenOrderMap: _fallenOrderMap,
//         trailPoints: _carTrail.points,
//         standingCount: _standingCount,
//         fallenCount: _fallenCount,
//       )),
//       // Play/pause tap
//       GestureDetector(
//         onTap: () {
//           setState(() {
//             _videoPlayer!.value.isPlaying
//                 ? _videoPlayer!.pause()
//                 : _videoPlayer!.play();
//           });
//         },
//       ),
//     ]);
//   }

//   Widget _buildBottomBar() {
//     return Container(
//       color: Colors.black,
//       padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
//       child: Row(
//         mainAxisAlignment: MainAxisAlignment.spaceBetween,
//         children: [
//           if (_mode == InputMode.video)
//             ElevatedButton.icon(
//               onPressed: _pickVideo,
//               icon: const Icon(Icons.folder_open),
//               label: const Text('Choose Video'),
//               style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
//             )
//           else
//             const SizedBox(),

//           IconButton(
//             icon: const Icon(Icons.refresh, color: Colors.white, size: 28),
//             onPressed: _resetGame,
//             tooltip: 'Reset game',
//           ),
//         ],
//       ),
//     );
//   }
// }






// sha8all


// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:file_picker/file_picker.dart';
// import 'package:video_player/video_player.dart';
// import 'package:permission_handler/permission_handler.dart';
// import 'package:image/image.dart' as img;

// import 'detector.dart';
// import 'tracker.dart';
// import 'overlay_painter.dart';

// enum InputMode { camera, video }

// class BowlingPage extends StatefulWidget {
//   const BowlingPage({super.key});
//   @override
//   State<BowlingPage> createState() => _BowlingPageState();
// }

// class _BowlingPageState extends State<BowlingPage> {
//   InputMode _mode = InputMode.camera;
//   CameraController? _camera;
//   VideoPlayerController? _videoPlayer;
  
//   final Detector _detector = Detector();
//   final CarTrail _carTrail = CarTrail();
//   final PinTracker _pinTracker = PinTracker();
  
//   List<Detection> _detections = [];
//   Map<int, int> _fallenOrderMap = {};
//   bool _inferenceRunning = false;
//   int _standingCount = 0;
//   int _fallenCount = 0;

//   @override
//   void initState() {
//     super.initState();
//     _initDetector();
//     _setupCamera();
//   }

//   Future<void> _initDetector() async {
//     await _detector.init();
//     _detector.resultsStream.listen((results) {
//       if (!mounted) return;
//       setState(() {
//         _detections = results;
//         _processDetections(results);
//         _inferenceRunning = false;
//       });
//     });
//   }

//   void _processDetections(List<Detection> results) {
//     final car = results.where((d) => d.classId == 1).toList();
//     _carTrail.update(car.isEmpty ? null : car.first.box.center);

//     final standing = results.where((d) => d.classId == 3).toList();
//     final fallen = results.where((d) => d.classId == 2).toList();
    
//     _standingCount = standing.length;
//     _fallenCount = fallen.length;
//     _fallenOrderMap = _pinTracker.update(fallen, const Size(640, 640));
//   }

//   Future<void> _setupCamera() async {
//     final cameras = await availableCameras();
//     if (cameras.isEmpty) return;
//     _camera = CameraController(cameras[0], ResolutionPreset.medium, enableAudio: false);
//     await _camera!.initialize();
//     _camera!.startImageStream((image) {
//       if (!_inferenceRunning && _mode == InputMode.camera) {
//         _inferenceRunning = true;
//         _detector.processFrame(_convertYUV420ToRGB(image));
//       }
//     });
//     setState(() {});
//   }

//   List<int> _convertYUV420ToRGB(CameraImage image) {
//     // Basic YUV conversion to 640x640 RGB list
//     // (Ensure you implement your specific bytes-to-list logic here)
//     return List.filled(640 * 640 * 3, 0); 
//   }

//   Future<void> _pickVideo() async {
//     await Permission.videos.request();
//     FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.video);

//     if (result != null && result.files.single.path != null) {
//       _videoPlayer?.dispose();
//       _videoPlayer = VideoPlayerController.file(File(result.files.single.path!))
//         ..initialize().then((_) {
//           setState(() {});
//           _videoPlayer!.play();
//           _videoPlayer!.setLooping(true);
//         });
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('RC Bowling Tracker'),
//         actions: [
//           DropdownButton<InputMode>(
//             value: _mode,
//             items: const [
//               DropdownMenuItem(value: InputMode.camera, child: Text("Live Camera")),
//               DropdownMenuItem(value: InputMode.video, child: Text("Upload Video")),
//             ],
//             onChanged: (val) => setState(() { _mode = val!; _detections = []; }),
//           )
//         ],
//       ),
//       body: Stack(
//         children: [
//           if (_mode == InputMode.camera && _camera != null) CameraPreview(_camera!),
//           if (_mode == InputMode.video && _videoPlayer != null) VideoPlayer(_videoPlayer!),
//           CustomPaint(
//             painter: OverlayPainter(
//               detections: _detections,
//               fallenOrderMap: _fallenOrderMap,
//               trailPoints: _carTrail.points,
//               standingCount: _standingCount,
//               fallenCount: _fallenCount,
//             ),
//             child: Container(),
//           ),
//         ],
//       ),
//       bottomNavigationBar: BottomAppBar(
//         child: Row(
//           mainAxisAlignment: MainAxisAlignment.spaceAround,
//           children: [
//             if (_mode == InputMode.video) 
//               IconButton(icon: const Icon(Icons.upload_file), onPressed: _pickVideo),
//             IconButton(icon: const Icon(Icons.refresh), onPressed: () => setState(() => _carTrail.reset())),
//           ],
//         ),
//       ),
//     );
//   }

//   @override
//   void dispose() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _detector.dispose();
//     super.dispose();
//   }
// }









// sha8all 2

// import 'dart:isolate';
// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:file_picker/file_picker.dart';
// import 'package:video_player/video_player.dart';
// import 'package:permission_handler/permission_handler.dart';

// import 'detector.dart';
// import 'tracker.dart';
// import 'overlay_painter.dart';

// enum InputMode { camera, video }

// class BowlingPage extends StatefulWidget {
//   const BowlingPage({super.key});
//   @override
//   State<BowlingPage> createState() => _BowlingPageState();
// }

// class _BowlingPageState extends State<BowlingPage> {
//   InputMode _mode = InputMode.camera;
//   CameraController? _camera;
//   VideoPlayerController? _videoPlayer;
  
//   Isolate? _isolate;
//   SendPort? _toDetector;
//   final ReceivePort _fromDetector = ReceivePort();
//   bool _inferenceRunning = false;

//   final CarTrail _carTrail = CarTrail();
//   final PinTracker _pinTracker = PinTracker();
//   List<Detection> _detections = [];
//   Map<int, int> _fallenOrderMap = {};
//   int _standingCount = 0;
//   int _fallenCount = 0;

//   @override
//   void initState() {
//     super.initState();
//     _startIsolate();
//     _initCamera();
//   }

//   void _startIsolate() async {
//     _isolate = await Isolate.spawn(detectorIsolate, _fromDetector.sendPort);
//     _fromDetector.listen((msg) {
//       if (msg is SendPort) {
//         _toDetector = msg;
//       } else if (msg is List<Detection>) {
//         if (mounted) {
//           setState(() {
//             _detections = msg;
//             _processDetections(msg);
//             _inferenceRunning = false;
//           });
//         }
//       }
//     });
//   }

//   void _processDetections(List<Detection> results) {
//     final car = results.where((d) => d.classId == 1).toList();
//     _carTrail.update(car.isEmpty ? null : car.first.box.center);
//     final standing = results.where((d) => d.classId == 3).toList();
//     final fallen = results.where((d) => d.classId == 2).toList();
//     _standingCount = standing.length;
//     _fallenCount = fallen.length;
//     _fallenOrderMap = _pinTracker.update(fallen, const Size(640, 640));
//   }

//   Future<void> _initCamera() async {
//     final cams = await availableCameras();
//     if (cams.isEmpty) return;
//     _camera = CameraController(cams[0], ResolutionPreset.medium, enableAudio: false);
//     await _camera!.initialize();
//     _camera!.startImageStream((image) {
//       if (!_inferenceRunning && _mode == InputMode.camera && _toDetector != null) {
//         _inferenceRunning = true;
//         // You would insert your actual YUV->RGB 640x640 logic here
//         _toDetector!.send(InferenceRequest(List.filled(640*640*3, 0), _fromDetector.sendPort));
//       }
//     });
//     if (mounted) setState(() {});
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       appBar: AppBar(
//         backgroundColor: Colors.black,
//         elevation: 0,
//         title: const Text('RC BOWLING AI', 
//           style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 2)),
//         centerTitle: true,
//         actions: [
//           IconButton(
//             icon: Icon(_mode == InputMode.camera ? Icons.videocam : Icons.folder, color: Colors.orange),
//             onPressed: () => setState(() {
//               _mode = _mode == InputMode.camera ? InputMode.video : InputMode.camera;
//               _detections = [];
//             }),
//           )
//         ],
//       ),
//       body: Column(
//         children: [
//           Expanded(
//             child: Container(
//               margin: const EdgeInsets.all(16),
//               clipBehavior: Clip.antiAlias, // Fixed: Moved out of BoxDecoration
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(24),
//                 border: Border.all(color: Colors.white10, width: 1),
//               ),
//               child: Stack(
//                 fit: StackFit.expand,
//                 children: [
//                   if (_mode == InputMode.camera && _camera != null) CameraPreview(_camera!),
//                   if (_mode == InputMode.video && _videoPlayer != null) VideoPlayer(_videoPlayer!),
//                   CustomPaint(
//                     painter: OverlayPainter(
//                       detections: _detections,
//                       fallenOrderMap: _fallenOrderMap,
//                       trailPoints: _carTrail.points,
//                       standingCount: _standingCount,
//                       fallenCount: _fallenCount,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
//           _buildControls(),
//         ],
//       ),
//     );
//   }

//   Widget _buildControls() {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 30, left: 24, right: 24),
//       child: Row(
//         mainAxisAlignment: MainAxisAlignment.spaceBetween,
//         children: [
//           if (_mode == InputMode.video)
//             ElevatedButton.icon(
//               onPressed: _pickVideo,
//               icon: const Icon(Icons.add_to_photos),
//               label: const Text("GALLERY"),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.orange,
//                 foregroundColor: Colors.black,
//                 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
//               ),
//             )
//           else const SizedBox(width: 50),
//           FloatingActionButton(
//             backgroundColor: Colors.white10,
//             onPressed: () => setState(() { _carTrail.reset(); _pinTracker.reset(); }),
//             child: const Icon(Icons.refresh, color: Colors.white),
//           ),
//         ],
//       ),
//     );
//   }

//   Future<void> _pickVideo() async {
//     FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.video);
//     if (result != null && result.files.single.path != null) {
//       _videoPlayer?.dispose();
//       _videoPlayer = VideoPlayerController.file(File(result.files.single.path!))
//         ..initialize().then((_) => setState(() => _videoPlayer!.play()));
//     }
//   }

//   @override
//   void dispose() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     super.dispose();
//   }
// }









// working


// import 'dart:isolate';
// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:file_picker/file_picker.dart';
// import 'package:video_player/video_player.dart';
// import 'package:permission_handler/permission_handler.dart';

// import 'detector.dart';
// import 'tracker.dart';
// import 'overlay_painter.dart';

// enum InputMode { camera, video }

// class BowlingPage extends StatefulWidget {
//   const BowlingPage({super.key});
//   @override
//   State<BowlingPage> createState() => _BowlingPageState();
// }

// class _BowlingPageState extends State<BowlingPage> {
//   InputMode _mode = InputMode.camera;
//   CameraController? _camera;
//   VideoPlayerController? _videoPlayer;
  
//   Isolate? _isolate;
//   SendPort? _toDetector;
//   final ReceivePort _fromDetector = ReceivePort();
//   bool _inferenceRunning = false;

//   final CarTrail _carTrail = CarTrail();
//   final PinTracker _pinTracker = PinTracker();
//   List<Detection> _detections = [];
//   Map<int, int> _fallenOrderMap = {};
//   int _standingCount = 0;
//   int _fallenCount = 0;

//   @override
//   void initState() {
//     super.initState();
//     _initAll();
//   }

//   void _initAll() {
//     _startIsolate();
//     _setupCamera();
//   }

//   // The Reload Functionality
//   void _reloadPage() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     _carTrail.reset();
//     _pinTracker.reset();
//     setState(() {
//       _detections = [];
//       _standingCount = 0;
//       _fallenCount = 0;
//       _inferenceRunning = false;
//     });
//     _initAll();
//   }

//   void _startIsolate() async {
//     _isolate = await Isolate.spawn(detectorIsolate, _fromDetector.sendPort);
//     _fromDetector.listen((msg) {
//       if (msg is SendPort) {
//         _toDetector = msg;
//       } else if (msg is List<Detection>) {
//         if (!mounted) return;
//         setState(() {
//           _detections = msg;
//           _processDetections(msg);
//           _inferenceRunning = false;
//         });
//       }
//     });
//   }

//   void _processDetections(List<Detection> results) {
//     final car = results.where((d) => d.classId == 1).toList();
//     _carTrail.update(car.isEmpty ? null : car.first.box.center);
//     final standing = results.where((d) => d.classId == 3).toList();
//     final fallen = results.where((d) => d.classId == 2).toList();
//     _standingCount = standing.length;
//     _fallenCount = fallen.length;
//     _fallenOrderMap = _pinTracker.update(fallen, const Size(640, 640));
//   }

//   Future<void> _setupCamera() async {
//     final cams = await availableCameras();
//     if (cams.isEmpty) return;
//     _camera = CameraController(cams[0], ResolutionPreset.medium, enableAudio: false);
//     await _camera!.initialize();
//     _camera!.startImageStream((image) {
//       if (!_inferenceRunning && _mode == InputMode.camera && _toDetector != null) {
//         _inferenceRunning = true;
//         _toDetector!.send(InferenceRequest(List.filled(640*640*3, 0), _fromDetector.sendPort));
//       }
//     });
//     if (mounted) setState(() {});
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       appBar: AppBar(
//         backgroundColor: Colors.black,
//         elevation: 0,
//         title: const Text('RC BOWLING AI', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
//         centerTitle: true,
//       ),
//       body: Column(
//         children: [
//           // THE TWO TOP BUTTONS
//           Padding(
//             padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//             child: Row(
//               children: [
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed: () => setState(() => _mode = InputMode.camera),
//                     icon: const Icon(Icons.camera_alt),
//                     label: const Text("LIVE CAMERA"),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: _mode == InputMode.camera ? Colors.orange : Colors.grey[900],
//                       foregroundColor: Colors.white,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed: () => setState(() => _mode = InputMode.video),
//                     icon: const Icon(Icons.upload_file),
//                     label: const Text("UPLOAD VIDEO"),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: _mode == InputMode.video ? Colors.orange : Colors.grey[900],
//                       foregroundColor: Colors.white,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
          
//           Expanded(
//             child: Container(
//               margin: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(20),
//                 border: Border.all(color: Colors.white10),
//               ),
//               clipBehavior: Clip.antiAlias,
//               child: Stack(
//                 fit: StackFit.expand,
//                 children: [
//                   if (_mode == InputMode.camera && _camera != null) CameraPreview(_camera!),
//                   if (_mode == InputMode.video && _videoPlayer != null) 
//                     Center(child: AspectRatio(aspectRatio: _videoPlayer!.value.aspectRatio, child: VideoPlayer(_videoPlayer!))),
//                   CustomPaint(
//                     painter: OverlayPainter(
//                       detections: _detections,
//                       fallenOrderMap: _fallenOrderMap,
//                       trailPoints: _carTrail.points,
//                       standingCount: _standingCount,
//                       fallenCount: _fallenCount,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
          
//           // BOTTOM BAR WITH RELOAD
//           Padding(
//             padding: const EdgeInsets.only(bottom: 20, left: 20, right: 20),
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.spaceBetween,
//               children: [
//                 if (_mode == InputMode.video)
//                   ElevatedButton(
//                     onPressed: _pickVideo,
//                     style: ElevatedButton.styleFrom(backgroundColor: Colors.white10),
//                     child: const Text("SELECT FROM GALLERY"),
//                   )
//                 else const SizedBox(),
//                 IconButton(
//                   onPressed: _reloadPage, // Full Refresh
//                   icon: const Icon(Icons.refresh, color: Colors.orange, size: 35),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Future<void> _pickVideo() async {
//     FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.video);
//     if (result != null && result.files.single.path != null) {
//       _videoPlayer?.dispose();
//       _videoPlayer = VideoPlayerController.file(File(result.files.single.path!))
//         ..initialize().then((_) => setState(() => _videoPlayer!.play()));
//     }
//   }

//   @override
//   void dispose() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     super.dispose();
//   }
// }











// sha8allll


// import 'dart:isolate';
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:file_picker/file_picker.dart';
// import 'package:video_player/video_player.dart';

// import 'detector.dart';
// import 'tracker.dart';
// import 'overlay_painter.dart';

// enum InputMode { camera, video }

// class BowlingPage extends StatefulWidget {
//   const BowlingPage({super.key});
//   @override
//   State<BowlingPage> createState() => _BowlingPageState();
// }

// class _BowlingPageState extends State<BowlingPage> {
//   InputMode _mode = InputMode.camera;
//   CameraController? _camera;
//   VideoPlayerController? _videoPlayer;
  
//   Isolate? _isolate;
//   SendPort? _toDetector;
//   final ReceivePort _fromDetector = ReceivePort();
//   bool _inferenceRunning = false;

//   final CarTrail _carTrail = CarTrail();
//   final PinTracker _pinTracker = PinTracker();
//   List<Detection> _detections = [];
//   Map<int, int> _fallenOrderMap = {};
//   int _standingCount = 0;
//   int _fallenCount = 0;

//   @override
//   void initState() {
//     super.initState();
//     _initAll();
//   }

//   void _initAll() {
//     _startIsolate();
//     _setupCamera();
//   }

//   void _reloadPage() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     _carTrail.reset();
//     _pinTracker.reset();
//     setState(() {
//       _detections = [];
//       _standingCount = 0;
//       _fallenCount = 0;
//       _inferenceRunning = false;
//       _camera = null;
//       _videoPlayer = null;
//     });
//     _initAll();
//   }

//   void _startIsolate() async {
//     _isolate = await Isolate.spawn(detectorIsolate, _fromDetector.sendPort);
//     _fromDetector.listen((msg) {
//       if (msg is SendPort) {
//         _toDetector = msg;
//       } else if (msg is List<Detection>) {
//         if (!mounted) return;
//         setState(() {
//           _detections = msg;
//           _processDetections(msg);
//           _inferenceRunning = false;
//         });
//       }
//     });
//   }

//   void _processDetections(List<Detection> results) {
//     final car = results.where((d) => d.classId == 1).toList();
//     _carTrail.update(car.isEmpty ? null : car.first.box.center);
//     final standing = results.where((d) => d.classId == 3).toList();
//     final fallen = results.where((d) => d.classId == 2).toList();
//     _standingCount = standing.length;
//     _fallenCount = fallen.length;
//     _fallenOrderMap = _pinTracker.update(fallen, const Size(640, 640));
//   }

//   Future<void> _setupCamera() async {
//     final cams = await availableCameras();
//     if (cams.isEmpty) return;
//     _camera = CameraController(cams[0], ResolutionPreset.medium, enableAudio: false);
//     await _camera!.initialize();
    
//     _camera!.startImageStream((image) {
//       if (!_inferenceRunning && _mode == InputMode.camera && _toDetector != null) {
//         _inferenceRunning = true;
//         // Sending actual converted bytes instead of an empty list
//         final bytes = _convertYUV420ToRGB(image);
//         _toDetector!.send(InferenceRequest(bytes, _fromDetector.sendPort));
//       }
//     });
//     if (mounted) setState(() {});
//   }

//   // Actual YUV to RGB conversion to prevent black screen
//   Uint8List _convertYUV420ToRGB(CameraImage image) {
//     final int width = image.width;
//     final int height = image.height;
//     final out = Uint8List(640 * 640 * 3);
    
//     for (int y = 0; y < 640; y++) {
//       for (int x = 0; x < 640; x++) {
//         if (y < height && x < width) {
//           final int yIndex = y * image.planes[0].bytesPerRow + x;
//           final int uvIndex = (y ~/ 2) * image.planes[1].bytesPerRow + (x ~/ 2) * image.planes[1].bytesPerPixel!;
          
//           final int yValue = image.planes[0].bytes[yIndex];
//           final int uValue = image.planes[1].bytes[uvIndex] - 128;
//           final int vValue = image.planes[2].bytes[uvIndex] - 128;

//           int r = (yValue + 1.370705 * vValue).round().clamp(0, 255);
//           int g = (yValue - 0.337633 * uValue - 0.698001 * vValue).round().clamp(0, 255);
//           int b = (yValue + 1.732446 * uValue).round().clamp(0, 255);

//           final int outIndex = (y * 640 + x) * 3;
//           out[outIndex] = r;
//           out[outIndex + 1] = g;
//           out[outIndex + 2] = b;
//         }
//       }
//     }
//     return out;
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,
//       appBar: AppBar(
//         backgroundColor: Colors.black,
//         elevation: 0,
//         title: const Text('RC BOWLING AI', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
//         centerTitle: true,
//       ),
//       body: Column(
//         children: [
//           Padding(
//             padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//             child: Row(
//               children: [
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed: () => setState(() => _mode = InputMode.camera),
//                     icon: const Icon(Icons.camera_alt),
//                     label: const Text("LIVE CAMERA"),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: _mode == InputMode.camera ? Colors.orange : Colors.grey[900],
//                       foregroundColor: Colors.white,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed: () => setState(() => _mode = InputMode.video),
//                     icon: const Icon(Icons.upload_file),
//                     label: const Text("UPLOAD VIDEO"),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: _mode == InputMode.video ? Colors.orange : Colors.grey[900],
//                       foregroundColor: Colors.white,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           Expanded(
//             child: Container(
//               margin: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(20),
//                 border: Border.all(color: Colors.white10),
//               ),
//               clipBehavior: Clip.antiAlias,
//               child: Stack(
//                 fit: StackFit.expand,
//                 children: [
//                   if (_mode == InputMode.camera && _camera != null && _camera!.value.isInitialized) 
//                     CameraPreview(_camera!),
//                   if (_mode == InputMode.video && _videoPlayer != null && _videoPlayer!.value.isInitialized) 
//                     Center(child: AspectRatio(aspectRatio: _videoPlayer!.value.aspectRatio, child: VideoPlayer(_videoPlayer!))),
//                   CustomPaint(
//                     painter: OverlayPainter(
//                       detections: _detections,
//                       fallenOrderMap: _fallenOrderMap,
//                       trailPoints: _carTrail.points,
//                       standingCount: _standingCount,
//                       fallenCount: _fallenCount,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
//           Padding(
//             padding: const EdgeInsets.only(bottom: 20, left: 20, right: 20),
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.spaceBetween,
//               children: [
//                 if (_mode == InputMode.video)
//                   ElevatedButton(
//                     onPressed: _pickVideo,
//                     style: ElevatedButton.styleFrom(backgroundColor: Colors.white10),
//                     child: const Text("SELECT FROM GALLERY"),
//                   )
//                 else const SizedBox(),
//                 IconButton(
//                   onPressed: _reloadPage,
//                   icon: const Icon(Icons.refresh, color: Colors.orange, size: 35),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Future<void> _pickVideo() async {
//     FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.video);
//     if (result != null && result.files.single.path != null) {
//       _videoPlayer?.dispose();
//       _videoPlayer = VideoPlayerController.file(File(result.files.single.path!))
//         ..initialize().then((_) {
//           setState(() {});
//           _videoPlayer!.play();
//           _videoPlayer!.setLooping(true);
//         });
//     }
//   }

//   @override
//   void dispose() {
//     _camera?.dispose();
//     _videoPlayer?.dispose();
//     _isolate?.kill();
//     super.dispose();
//   }
//}









// bowling_page.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:image/image.dart' as img;

import 'detector.dart';
import 'tracker.dart';
import 'overlay_painter.dart';

enum InputMode { camera, video }

class BowlingPage extends StatefulWidget {
  const BowlingPage({super.key});
  @override
  State<BowlingPage> createState() => _BowlingPageState();
}

class _BowlingPageState extends State<BowlingPage> {
  InputMode _mode = InputMode.camera;

  CameraController?      _camera;
  VideoPlayerController? _videoPlayer;
  bool                   _videoRunning = false;

  // Isolate comms
  SendPort?    _toDetector;
  ReceivePort? _fromDetector;
  Isolate?     _isolate;
  bool         _inferenceRunning = false;

  // Detection state
  List<Detection> _detections     = [];
  Map<int, int>   _fallenOrderMap  = {};
  List<String>    _timestamps      = [];
  int             _standingCount   = 0;
  int             _fallenCount     = 0;

  final _carTrail   = CarTrail();
  final _pinTracker = PinTracker();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await _bootIsolate();
    await _initCamera();
  }

  // ── Boot isolate — model loaded on main thread ────────────────────────────
  Future<void> _bootIsolate() async {
    _fromDetector = ReceivePort();

    // spawnDetectorIsolate loads model bytes via rootBundle (main thread)
    // then spawns isolate and returns its SendPort
    try {
      _toDetector = await spawnDetectorIsolate();
    } catch (e) {
      debugPrint('[Main] ❌ Failed to spawn isolate: $e');
      return;
    }

    _fromDetector!.listen((msg) {
      if (msg is List<Detection>) {
        if (!mounted) return;
        setState(() {
          _detections       = msg;
          _inferenceRunning = false;
          _processDetections(msg);
        });
      }
    });
  }

  void _processDetections(List<Detection> results) {
    final car      = results.where((d) => d.classId == 1).toList();
    final standing = results.where((d) => d.classId == 3).toList();
    final fallen   = results.where((d) => d.classId == 2).toList();

    _carTrail.update(car.isEmpty ? null : car.first.box.center);
    _standingCount  = standing.length;
    _fallenOrderMap = _pinTracker.update(fallen);
    _fallenCount    = _pinTracker.fallenCount;
    _timestamps     = _pinTracker.timestamps;
  }

  void _sendFrame(Uint8List rgb640) {
    if (_inferenceRunning || _toDetector == null || _fromDetector == null) return;
    _inferenceRunning = true;
    _toDetector!.send(InferenceRequest(rgb640, _fromDetector!.sendPort));
  }

  // ── Camera ────────────────────────────────────────────────────────────────
  Future<void> _initCamera() async {
    final cams = await availableCameras();
    if (cams.isEmpty) return;

    final cam = cams.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cams.first,
    );

    _camera = CameraController(
      cam, ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await _camera!.initialize();
      if (!mounted) return;
      _camera!.startImageStream(_onCameraFrame);
      setState(() {});
    } catch (e) {
      debugPrint('[Camera] init error: $e');
    }
  }

  void _onCameraFrame(CameraImage image) {
    if (_mode != InputMode.camera) return;
    _sendFrame(_yuv420ToRgb640(image));
  }

  Uint8List _yuv420ToRgb640(CameraImage image) {
    final srcW  = image.width;
    final srcH  = image.height;
    final out   = Uint8List(640 * 640 * 3);
    final yP    = image.planes[0];
    final uP    = image.planes[1];
    final vP    = image.planes[2];

    for (int dy = 0; dy < 640; dy++) {
      for (int dx = 0; dx < 640; dx++) {
        final sx = (dx * srcW / 640).toInt().clamp(0, srcW - 1);
        final sy = (dy * srcH / 640).toInt().clamp(0, srcH - 1);

        final yIdx = sy * yP.bytesPerRow + sx;
        final uIdx = (sy ~/ 2) * uP.bytesPerRow + (sx ~/ 2) * (uP.bytesPerPixel ?? 1);

        final yv = yP.bytes[yIdx];
        final u  = uP.bytes[uIdx] - 128;
        final v  = vP.bytes[uIdx] - 128;

        final idx = (dy * 640 + dx) * 3;
        out[idx]     = (yv + 1.402    * v).round().clamp(0, 255);
        out[idx + 1] = (yv - 0.344136 * u - 0.714136 * v).round().clamp(0, 255);
        out[idx + 2] = (yv + 1.772    * u).round().clamp(0, 255);
      }
    }
    return out;
  }

  // ── Video ─────────────────────────────────────────────────────────────────
  Future<void> _pickVideo() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.video);
    if (result == null || result.files.single.path == null) return;

    _videoRunning = false;
    _videoPlayer?.dispose();
    _resetTracking();

    _videoPlayer = VideoPlayerController.file(File(result.files.single.path!));
    await _videoPlayer!.initialize();
    if (!mounted) return;
    setState(() {});
    _videoPlayer!.play();
    _videoRunning = true;
    _runVideoInference(result.files.single.path!);
  }

  void _runVideoInference(String path) async {
    final vp = _videoPlayer;
    if (vp == null) return;

    while (_videoRunning && mounted) {
      await Future.delayed(const Duration(milliseconds: 100)); // ~10 fps
      if (!_videoRunning || !mounted) break;
      if (!(vp.value.isPlaying)) continue;
      if (_inferenceRunning) continue;

      try {
        final fileBytes = await File(path).readAsBytes();
        final decoded   = img.decodeImage(fileBytes);
        if (decoded == null) continue;

        final resized = img.copyResize(decoded, width: 640, height: 640);
        final rgb = Uint8List(640 * 640 * 3);
        for (int y = 0; y < 640; y++) {
          for (int x = 0; x < 640; x++) {
            final px  = resized.getPixel(x, y);
            final idx = (y * 640 + x) * 3;
            rgb[idx]     = px.r.toInt();
            rgb[idx + 1] = px.g.toInt();
            rgb[idx + 2] = px.b.toInt();
          }
        }
        _sendFrame(rgb);
      } catch (e) {
        debugPrint('[Video] frame error: $e');
      }
    }
  }

  // ── Reset ─────────────────────────────────────────────────────────────────
  void _resetTracking() {
    _carTrail.reset();
    _pinTracker.reset();
    setState(() {
      _detections     = [];
      _fallenOrderMap = {};
      _timestamps     = [];
      _standingCount  = 0;
      _fallenCount    = 0;
      _inferenceRunning = false;
    });
  }

  void _resetAll() {
    _videoRunning = false;
    _videoPlayer?.dispose();
    _videoPlayer = null;
    _resetTracking();
    setState(() {});
  }

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text('RC BOWLING AI',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        centerTitle: true,
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            _modeBtn('LIVE CAMERA',  Icons.camera_alt,   InputMode.camera),
            const SizedBox(width: 10),
            _modeBtn('UPLOAD VIDEO', Icons.upload_file,  InputMode.video),
          ]),
        ),

        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white10),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              if (_mode == InputMode.camera &&
                  _camera != null && _camera!.value.isInitialized)
                CameraPreview(_camera!),

              if (_mode == InputMode.video &&
                  _videoPlayer != null && _videoPlayer!.value.isInitialized)
                Center(child: AspectRatio(
                  aspectRatio: _videoPlayer!.value.aspectRatio,
                  child: VideoPlayer(_videoPlayer!),
                )),

              if ((_mode == InputMode.camera && _camera == null) ||
                  (_mode == InputMode.video  && _videoPlayer == null))
                const Center(child: Text('Initialising...',
                    style: TextStyle(color: Colors.white54))),

              CustomPaint(painter: OverlayPainter(
                detections:     _detections,
                fallenOrderMap: _fallenOrderMap,
                trailPoints:    _carTrail.points,
                standingCount:  _standingCount,
                fallenCount:    _fallenCount,
                timestamps:     _timestamps,
              )),
            ]),
          ),
        ),

        Padding(
          padding: const EdgeInsets.only(bottom: 20, left: 20, right: 20, top: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (_mode == InputMode.video)
                ElevatedButton.icon(
                  onPressed: _pickVideo,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('SELECT VIDEO'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white10,
                    foregroundColor: Colors.white,
                  ),
                )
              else
                const SizedBox(),
              IconButton(
                onPressed: _resetAll,
                icon: const Icon(Icons.refresh, color: Colors.orange, size: 35),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _modeBtn(String label, IconData icon, InputMode mode) {
    final active = _mode == mode;
    return Expanded(
      child: ElevatedButton.icon(
        onPressed: () {
          if (_mode == mode) return;
          _videoRunning = false;
          setState(() => _mode = mode);
          if (mode == InputMode.camera) {
            _camera?.startImageStream(_onCameraFrame);
          } else {
            _camera?.stopImageStream();
          }
        },
        icon:  Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: active ? Colors.orange : Colors.grey[900],
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _videoRunning = false;
    _camera?.dispose();
    _videoPlayer?.dispose();
    _isolate?.kill(priority: Isolate.immediate);
    _fromDetector?.close();
    super.dispose();
  }
}