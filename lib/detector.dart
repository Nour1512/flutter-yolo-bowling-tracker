// detector.dart — TFLite inference + postprocessing
// Fixed: InferenceRequest constructor, tflite_flutter 0.10.4 compatible

// import 'dart:isolate';
// import 'dart:typed_data';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';
// import 'package:image/image.dart' as img;

// // ── Detection result ──────────────────────────────────────────────────────────
// class Detection {
//   final Rect box;     // dart:ui Rect, normalised [0..1]
//   final int classId; // 0=ball 1=car 2=fallen 3=standing
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// // ── Message sent to the isolate each frame ────────────────────────────────────
// class InferenceRequest {
//   final List<int> rgbBytes;   // removed width/height — always 640x640
//   final SendPort replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// // ── Isolate entry point ───────────────────────────────────────────────────────
// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   mainPort.send(receivePort.sendPort);

//   // Load model using file path string — avoids UnmodifiableUint8ListView bug
//   // in tflite_flutter 0.10.4 when using fromAsset inside an isolate
//   final interpreter = await Interpreter.fromAsset(
//     'assets/model.tflite',
//     options: InterpreterOptions()..threads = 2,
//   );
//   interpreter.allocateTensors();

//   print('[Detector] Input  shape: ${interpreter.getInputTensor(0).shape}');
//   print('[Detector] Output shape: ${interpreter.getOutputTensor(0).shape}');

//   await for (final msg in receivePort) {
//     if (msg is! InferenceRequest) continue;

//     // 1. Build float input [1, 640, 640, 3]
//     final inputList = List<double>.generate(
//       1 * 640 * 640 * 3,
//       (i) => msg.rgbBytes[i] / 255.0,
//     );

//     // tflite_flutter 0.10.4 expects a nested list matching the shape
//     // Shape [1, 640, 640, 3] → wrap accordingly
//     final input = _reshape3D(inputList, 640, 640, 3);

//     // 2. Output shape [1, 8, 8400]
//     final output = <Object>[
//       List.generate(8, (_) => List<double>.filled(8400, 0.0))
//     ];

//     interpreter.runForMultipleInputs([input], {0: output[0]});

//     final rows = output[0] as List<List<double>>; // shape [8][8400]

//     // 3. Parse 8400 boxes
//     const double confThreshold = 0.55;
//     final detections = <Detection>[];

//     for (int b = 0; b < 8400; b++) {
//       double bestConf = 0;
//       int bestCls = 0;
//       for (int c = 4; c < 8; c++) {
//         if (rows[c][b] > bestConf) {
//           bestConf = rows[c][b];
//           bestCls  = c - 4;
//         }
//       }
//       if (bestConf < confThreshold) continue;

//       final cx = rows[0][b] / 640.0;
//       final cy = rows[1][b] / 640.0;
//       final w  = rows[2][b] / 640.0;
//       final h  = rows[3][b] / 640.0;

//       detections.add(Detection(
//         Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
//         bestCls,
//         bestConf,
//       ));
//     }

//     // 4. NMS per class
//     msg.replyPort.send(_nms(detections));
//   }
// }

// // Helper — reshape flat list into [1, H, W, C] nested list
// List _reshape3D(List<double> flat, int h, int w, int c) {
//   final batch = <List<List<List<double>>>>[];
//   int idx = 0;
//   final rows = <List<List<double>>>[];
//   for (int y = 0; y < h; y++) {
//     final cols = <List<double>>[];
//     for (int x = 0; x < w; x++) {
//       final channels = <double>[];
//       for (int ch = 0; ch < c; ch++) {
//         channels.add(flat[idx++]);
//       }
//       cols.add(channels);
//     }
//     rows.add(cols);
//   }
//   batch.add(rows);
//   return batch;
// }

// // ── NMS ───────────────────────────────────────────────────────────────────────
// List<Detection> _nms(List<Detection> dets, {double iouThreshold = 0.45}) {
//   dets.sort((a, b) => b.conf.compareTo(a.conf));
//   final kept = <Detection>[];
//   for (final d in dets) {
//     bool suppress = false;
//     for (final k in kept) {
//       if (k.classId == d.classId && _iou(d.box, k.box) > iouThreshold) {
//         suppress = true;
//         break;
//       }
//     }
//     if (!suppress) kept.add(d);
//   }
//   return kept;
// }

// double _iou(Rect a, Rect b) {
//   final ix = a.intersect(b);
//   if (ix.isEmpty) return 0.0;
//   final inter = ix.width * ix.height;
//   final union = a.width * a.height + b.width * b.height - inter;
//   return union == 0 ? 0.0 : inter / union;
// }










// supper laggy


// detector.dart — runs inference on the MAIN thread (fixes isolate asset loading bug)

// import 'dart:typed_data';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';
// import 'package:image/image.dart' as img;
// import 'package:camera/camera.dart';

// class Detection {
//   final Rect box;
//   final int classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class Detector {
//   Interpreter? _interpreter;
//   bool _isReady = false;

//   // Call once at startup
//   Future<void> init() async {
//     try {
//       _interpreter = await Interpreter.fromAsset(
//         'assets/model.tflite',
//         options: InterpreterOptions()..threads = 2,
//       );
//       _interpreter!.allocateTensors();
//       _isReady = true;
//       print('[Detector] Model loaded OK');
//       print('[Detector] Input  shape: ${_interpreter!.getInputTensor(0).shape}');
//       print('[Detector] Output shape: ${_interpreter!.getOutputTensor(0).shape}');
//     } catch (e) {
//       print('[Detector] FAILED to load model: $e');
//     }
//   }

//   bool get isReady => _isReady;

//   // Run inference on a camera frame — returns list of detections
//   List<Detection> detect(CameraImage camImg) {
//     if (!_isReady || _interpreter == null) return [];

//     try {
//       // 1. Convert camera image to RGB 640x640
//       final rgb = _cameraToRgb640(camImg);
//       if (rgb == null) return [];

//       // 2. Build input as nested list [1][640][640][3]
//       final input = _buildInput(rgb);

//       // 3. Output shape [1][8][8400]
//       final output = List.generate(8, (_) => List<double>.filled(8400, 0.0));

//       _interpreter!.runForMultipleInputs([input], {0: output});

//       // 4. Parse + NMS
//       return _parseOutput(output);
//     } catch (e) {
//       print('[Detector] inference error: $e');
//       return [];
//     }
//   }

//   // Run inference on a raw image (for video frames)
//   List<Detection> detectImage(img.Image image) {
//     if (!_isReady || _interpreter == null) return [];

//     try {
//       final resized = img.copyResize(image, width: 640, height: 640);
//       final rgb = <int>[];
//       for (int y = 0; y < 640; y++) {
//         for (int x = 0; x < 640; x++) {
//           final px = resized.getPixel(x, y);
//           rgb.add(px.r.toInt());
//           rgb.add(px.g.toInt());
//           rgb.add(px.b.toInt());
//         }
//       }

//       final input = _buildInput(rgb);
//       final output = List.generate(8, (_) => List<double>.filled(8400, 0.0));
//       _interpreter!.runForMultipleInputs([input], {0: output});
//       return _parseOutput(output);
//     } catch (e) {
//       print('[Detector] detectImage error: $e');
//       return [];
//     }
//   }

//   List _buildInput(List<int> rgb) {
//     // Shape: [1][640][640][3]
//     return List.generate(1, (_) =>
//       List.generate(640, (y) =>
//         List.generate(640, (x) =>
//           List.generate(3, (c) => rgb[(y * 640 + x) * 3 + c] / 255.0)
//         )
//       )
//     );
//   }

//   List<Detection> _parseOutput(List<List<double>> output) {
//     // output shape: [8][8400]
//     // rows 0-3 = cx,cy,w,h  rows 4-7 = class scores
//     const double confThreshold = 0.45;
//     final detections = <Detection>[];

//     for (int b = 0; b < 8400; b++) {
//       double bestConf = 0;
//       int bestCls = 0;
//       for (int c = 4; c < 8; c++) {
//         if (output[c][b] > bestConf) {
//           bestConf = output[c][b];
//           bestCls = c - 4;
//         }
//       }
//       if (bestConf < confThreshold) continue;

//       final cx = output[0][b] / 640.0;
//       final cy = output[1][b] / 640.0;
//       final w  = output[2][b] / 640.0;
//       final h  = output[3][b] / 640.0;

//       detections.add(Detection(
//         Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
//         bestCls,
//         bestConf,
//       ));
//     }

//     return _nms(detections);
//   }

//   List<Detection> _nms(List<Detection> dets, {double iouThreshold = 0.45}) {
//     dets.sort((a, b) => b.conf.compareTo(a.conf));
//     final kept = <Detection>[];
//     for (final d in dets) {
//       bool suppress = false;
//       for (final k in kept) {
//         if (k.classId == d.classId && _iou(d.box, k.box) > iouThreshold) {
//           suppress = true;
//           break;
//         }
//       }
//       if (!suppress) kept.add(d);
//     }
//     return kept;
//   }

//   double _iou(Rect a, Rect b) {
//     final ix = a.intersect(b);
//     if (ix.isEmpty) return 0.0;
//     final inter = ix.width * ix.height;
//     final union = a.width * a.height + b.width * b.height - inter;
//     return union == 0 ? 0.0 : inter / union;
//   }

//   List<int>? _cameraToRgb640(CameraImage camImg) {
//     img.Image? decoded;

//     if (camImg.format.group == ImageFormatGroup.yuv420) {
//       decoded = img.Image(width: camImg.width, height: camImg.height);
//       final yPlane = camImg.planes[0].bytes;
//       final uPlane = camImg.planes[1].bytes;
//       final vPlane = camImg.planes[2].bytes;
//       final uvRowStride   = camImg.planes[1].bytesPerRow;
//       final uvPixelStride = camImg.planes[1].bytesPerPixel ?? 1;

//       for (int y = 0; y < camImg.height; y++) {
//         for (int x = 0; x < camImg.width; x++) {
//           final yIdx  = y * camImg.planes[0].bytesPerRow + x;
//           final uvIdx = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;
//           final yVal  = yPlane[yIdx];
//           final uVal  = uPlane[uvIdx] - 128;
//           final vVal  = vPlane[uvIdx] - 128;
//           final r = (yVal + 1.402 * vVal).clamp(0, 255).toInt();
//           final g = (yVal - 0.344 * uVal - 0.714 * vVal).clamp(0, 255).toInt();
//           final b = (yVal + 1.772 * uVal).clamp(0, 255).toInt();
//           decoded.setPixelRgb(x, y, r, g, b);
//         }
//       }
//     } else if (camImg.format.group == ImageFormatGroup.bgra8888) {
//       decoded = img.Image.fromBytes(
//         width: camImg.width, height: camImg.height,
//         bytes: camImg.planes[0].bytes.buffer,
//         format: img.Format.uint8, numChannels: 4,
//         order: img.ChannelOrder.bgra,
//       );
//     } else {
//       return null;
//     }

//     final resized = img.copyResize(decoded, width: 640, height: 640);
//     final out = <int>[];
//     for (int y = 0; y < 640; y++) {
//       for (int x = 0; x < 640; x++) {
//         final px = resized.getPixel(x, y);
//         out.add(px.r.toInt());
//         out.add(px.g.toInt());
//         out.add(px.b.toInt());
//       }
//     }
//     return out;
//   }

//   void dispose() => _interpreter?.close();
// }












// sha8al



// import 'dart:isolate';
// import 'dart:ui';
// import 'package:tflite_flutter/tflite_flutter.dart';

// class Detection {
//   final Rect box;
//   final int classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class InferenceRequest {
//   final List<int> rgbBytes;
//   final SendPort replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// class Detector {
//   Isolate? _isolate;
//   SendPort? _toIsolate;
//   final ReceivePort _fromIsolate = ReceivePort();
//   bool _isReady = false;
//   bool get isReady => _isReady;

//   Future<void> init() async {
//     _isolate = await Isolate.spawn(_detectorIsolate, _fromIsolate.sendPort);
//     final firstMsg = await _fromIsolate.first;
//     _toIsolate = firstMsg as SendPort;
//     _isReady = true;
//   }

//   Stream<List<Detection>> get resultsStream => _fromIsolate.cast<List<Detection>>();

//   void processFrame(List<int> rgb) {
//     if (!_isReady || _toIsolate == null) return;
//     _toIsolate!.send(InferenceRequest(rgb, _fromIsolate.sendPort));
//   }

//   static void _detectorIsolate(SendPort mainPort) async {
//     final childReceivePort = ReceivePort();
//     mainPort.send(childReceivePort.sendPort);

//     final interpreter = await Interpreter.fromAsset(
//       'assets/model.tflite',
//       options: InterpreterOptions()..threads = 4,
//     );

//     await for (final msg in childReceivePort) {
//       if (msg is InferenceRequest) {
//         final input = [List.generate(640, (y) => List.generate(640, (x) {
//           final i = (y * 640 + x) * 3;
//           return [msg.rgbBytes[i]/255.0, msg.rgbBytes[i+1]/255.0, msg.rgbBytes[i+2]/255.0];
//         }))];
        
//         var output = {0: List.generate(1, (_) => List.generate(8, (_) => List<double>.filled(8400, 0.0)))};
//         interpreter.runForMultipleInputs([input], output);
        
//         final results = _parse(output[0]![0]);
//         msg.replyPort.send(results);
//       }
//     }
//   }

//   static List<Detection> _parse(List<List<double>> data) {
//     List<Detection> detections = [];
//     for (int i = 0; i < 8400; i++) {
//       double score = 0; int cls = -1;
//       for (int c = 4; c < 8; c++) {
//         if (data[c][i] > score) { score = data[c][i]; cls = c - 4; }
//       }
//       if (score < 0.45) continue;
//       detections.add(Detection(
//         Rect.fromCenter(center: Offset(data[0][i]/640, data[1][i]/640), width: data[2][i]/640, height: data[3][i]/640),
//         cls, score
//       ));
//     }
//     return _nms(detections);
//   }

//   static List<Detection> _nms(List<Detection> dets) {
//     dets.sort((a, b) => b.conf.compareTo(a.conf));
//     final kept = <Detection>[];
//     for (final d in dets) {
//       bool overlap = kept.any((k) => k.classId == d.classId && _iou(d.box, k.box) > 0.45);
//       if (!overlap) kept.add(d);
//     }
//     return kept;
//   }

//   static double _iou(Rect a, Rect b) {
//     final intersection = a.intersect(b);
//     if (intersection.width <= 0 || intersection.height <= 0) return 0.0;
//     final areaI = intersection.width * intersection.height;
//     final areaU = (a.width * a.height) + (b.width * b.height) - areaI;
//     return areaI / areaU;
//   }

//   void dispose() {
//     _isolate?.kill();
//     _fromIsolate.close();
//   }
// }




// sha8al 2


// import 'dart:isolate';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';
// import 'package:image/image.dart' as img;

// class Detection {
//   final Rect box;
//   final int classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class InferenceRequest {
//   final List<int> rgbBytes;
//   final SendPort replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   mainPort.send(receivePort.sendPort);

//   final interpreter = await Interpreter.fromAsset(
//     'assets/model.tflite',
//     options: InterpreterOptions()..threads = 4,
//   );

//   // This is the line that was causing the error
//   await for (final msg in receivePort) {
//     if (msg is InferenceRequest) {
//       // 640x640 input
//       var input = List.generate(1, (_) => List.generate(640, (y) => List.generate(640, (x) {
//         final i = (y * 640 + x) * 3;
//         return [msg.rgbBytes[i]/255.0, msg.rgbBytes[i+1]/255.0, msg.rgbBytes[i+2]/255.0];
//       })));

//       var output = {0: List.generate(1, (_) => List.generate(8, (_) => List<double>.filled(8400, 0.0)))};
//       interpreter.runForMultipleInputs([input], output);
      
//       final results = _parseOutput(output[0]![0]);
//       msg.replyPort.send(results);
//     }
//   }
// }

// List<Detection> _parseOutput(List<List<double>> data) {
//   List<Detection> detections = [];
//   for (int i = 0; i < 8400; i++) {
//     double score = 0; int cls = -1;
//     for (int c = 4; c < 8; c++) {
//       if (data[c][i] > score) { score = data[c][i]; cls = c - 4; }
//     }
//     if (score < 0.45) continue;
//     detections.add(Detection(
//       Rect.fromCenter(
//         center: Offset(data[0][i]/640, data[1][i]/640),
//         width: data[2][i]/640,
//         height: data[3][i]/640,
//       ),
//       cls, score,
//     ));
//   }
//   return _nms(detections);
// }

// List<Detection> _nms(List<Detection> dets) {
//   dets.sort((a, b) => b.conf.compareTo(a.conf));
//   final kept = <Detection>[];
//   for (final d in dets) {
//     bool overlap = kept.any((k) => k.classId == d.classId && _iou(d.box, k.box) > 0.45);
//     if (!overlap) kept.add(d);
//   }
//   return kept;
// }

// double _iou(Rect a, Rect b) {
//   final intersection = a.intersect(b);
//   if (intersection.width <= 0 || intersection.height <= 0) return 0.0;
//   final areaI = intersection.width * intersection.height;
//   final areaU = (a.width * a.height) + (b.width * b.height) - areaI;
//   return areaI / areaU;
// }








// working


// import 'dart:isolate';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';

// class Detection {
//   final Rect box;
//   final int classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class InferenceRequest {
//   final List<int> rgbBytes;
//   final SendPort replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   mainPort.send(receivePort.sendPort);

//   final interpreter = await Interpreter.fromAsset(
//     'assets/model.tflite',
//     options: InterpreterOptions()..threads = 4,
//   );

//   await for (final msg in receivePort) {
//     if (msg is InferenceRequest) {
//       var input = List.generate(1, (_) => List.generate(640, (y) => List.generate(640, (x) {
//         final i = (y * 640 + x) * 3;
//         return [msg.rgbBytes[i] / 255.0, msg.rgbBytes[i + 1] / 255.0, msg.rgbBytes[i + 2] / 255.0];
//       })));

//       var output = {0: List.generate(1, (_) => List.generate(8, (_) => List<double>.filled(8400, 0.0)))};
//       interpreter.runForMultipleInputs([input], output);
      
//       final results = _parseOutput(output[0]![0]);
//       msg.replyPort.send(results);
//     }
//   }
// }

// List<Detection> _parseOutput(List<List<double>> data) {
//   List<Detection> detections = [];
//   for (int i = 0; i < 8400; i++) {
//     double score = 0; int cls = -1;
//     for (int c = 4; c < 8; c++) {
//       if (data[c][i] > score) { score = data[c][i]; cls = c - 4; }
//     }
//     if (score < 0.45) continue;
//     detections.add(Detection(
//       Rect.fromCenter(
//         center: Offset(data[0][i] / 640, data[1][i] / 640),
//         width: data[2][i] / 640,
//         height: data[3][i] / 640,
//       ),
//       cls, score,
//     ));
//   }
//   return _nms(detections);
// }

// List<Detection> _nms(List<Detection> dets) {
//   dets.sort((a, b) => b.conf.compareTo(a.conf));
//   final kept = <Detection>[];
//   for (final d in dets) {
//     bool overlap = kept.any((k) => k.classId == d.classId && _iou(d.box, k.box) > 0.45);
//     if (!overlap) kept.add(d);
//   }
//   return kept;
// }

// double _iou(Rect a, Rect b) {
//   final intersection = a.intersect(b);
//   if (intersection.width <= 0 || intersection.height <= 0) return 0.0;
//   final areaI = intersection.width * intersection.height;
//   final areaU = (a.width * a.height) + (b.width * b.height) - areaI;
//   return areaI / areaU;
// }







// sha8alaaaaa


// import 'dart:isolate';
// import 'dart:typed_data';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';

// class Detection {
//   final Rect box;
//   final int classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class InferenceRequest {
//   final Uint8List rgbBytes; 
//   final SendPort replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   mainPort.send(receivePort.sendPort);

//   final interpreter = await Interpreter.fromAsset(
//     'assets/model.tflite',
//     options: InterpreterOptions()..threads = 4,
//   );

//   final outputTensor = interpreter.getOutputTensors().first;
//   final double scale = outputTensor.params.scale ?? 1.0;
//   final int zeroPoint = outputTensor.params.zeroPoint ?? 0;

//   // We use Uint8List because your model is INT8

//   // 8ayart deehh
//   var input = Uint8List(1 * 640 * 640 * 3).reshape([1, 640, 640, 3]);

//   await for (final msg in receivePort) {
//     if (msg is InferenceRequest) {
//       // Pass raw bytes (0-255) directly
//       input[0].asUint8List().setAll(0, msg.rgbBytes);

//       final outputShape = outputTensor.shape;
//       final outputBuffer = Uint8List(outputShape.reduce((a, b) => a * b)).reshape(outputShape);
      
//       interpreter.runForMultipleInputs([input], {0: outputBuffer});

//       final results = _parse(outputBuffer[0], outputShape, scale, zeroPoint);
//       msg.replyPort.send(results);
//     }
//   }
// }

// List<Detection> _parse(dynamic rawData, List<int> shape, double scale, int zeroPoint) {
//   List<Detection> detections = [];
  
//   // INT8 models require this formula to get the real decimal value:
//   // real_value = (integer_value - zero_point) * scale
//   double dequantize(int value) => (value - zeroPoint) * scale;

//   // From your notebook: shape is [1, 8, 8400]
//   // shape[1] = 8 (4 coords + 4 classes)
//   // shape[2] = 8400 (number of boxes)
//   final int numBoxes = shape[2]; 

//   for (int i = 0; i < numBoxes; i++) {
//     double maxClassScore = 0;
//     int detectedClass = -1;

//     // 1. Check your 4 bowling classes at indices 4, 5, 6, and 7
//     for (int c = 4; c < 8; c++) {
//       double score = dequantize(rawData[c][i]);
//       if (score > maxClassScore) {
//         maxClassScore = score;
//         detectedClass = c - 4;
//       }
//     }

//     // 2. Filter by confidence threshold
//     // Lower this to 0.20 temporarily to verify if anything appears
//     if (maxClassScore < 0.35) continue; 

//     // 3. Extract coordinates from indices 0, 1, 2, 3
//     // We normalize them by 640 as defined in your imgsz=640 export
//     double cx = dequantize(rawData[0][i]) / 640;
//     double cy = dequantize(rawData[1][i]) / 640;
//     double w = dequantize(rawData[2][i]) / 640;
//     double h = dequantize(rawData[3][i]) / 640;

//     detections.add(Detection(
//       Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
//       detectedClass,
//       maxClassScore,
//     ));
    
//     // Debug verification: This will show up in your VS Code console
//     print("Detected Class $detectedClass with score ${maxClassScore.toStringAsFixed(2)}");
//   }
//   return detections;
// }














// // detector.dart
// import 'dart:isolate';
// import 'dart:typed_data';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';

// // ── Detection result ──────────────────────────────────────────────────────────
// class Detection {
//   final Rect   box;      // normalised [0..1]
//   final int    classId;  // 0=ball 1=car 2=fallen 3=standing
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// // ── Message to isolate ────────────────────────────────────────────────────────
// class InferenceRequest {
//   final Uint8List rgbBytes; // 640*640*3 raw uint8 pixels
//   final SendPort  replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// // ── Isolate entry point ───────────────────────────────────────────────────────
// // mainPort is the SendPort of the MAIN isolate's ReceivePort.
// // Step 1: isolate creates its own ReceivePort and sends its SendPort back.
// // Step 2: main isolate stores that SendPort and uses it to send frames.
// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   // ✅ Send our SendPort back so bowling_page can talk to us
//   mainPort.send(receivePort.sendPort);

//   // Load model
//   late Interpreter interpreter;
//   try {
//     interpreter = await Interpreter.fromAsset(
//       'assets/model.tflite',
//       options: InterpreterOptions()..threads = 4,
//     );
//     interpreter.allocateTensors();
//     print('[Detector] Model loaded');
//     print('[Detector] Input  shape: ${interpreter.getInputTensor(0).shape}');
//     print('[Detector] Output shape: ${interpreter.getOutputTensor(0).shape}');
//   } catch (e) {
//     print('[Detector] FAILED to load model: $e');
//     return;
//   }

//   // Get output quantization params (needed for INT8 models)
//   final outTensor  = interpreter.getOutputTensor(0);
//   final scale      = outTensor.params.scale     ?? 1.0;
//   final zeroPoint  = outTensor.params.zeroPoint ?? 0;
//   final outShape   = outTensor.shape; // [1, 8, 8400]
//   print('[Detector] Output scale=$scale zeroPoint=$zeroPoint');

//   // Pre-allocate input buffer — shape [1, 640, 640, 3]
//   // For INT8 models input is also quantized (uint8 0-255 directly works)
//   final inputBuffer = Uint8List(1 * 640 * 640 * 3);

//   await for (final msg in receivePort) {
//     if (msg is! InferenceRequest) continue;

//     // ── Fill input ──────────────────────────────────────────────────────────
//     inputBuffer.setAll(0, msg.rgbBytes);
//     // Reshape as [1,640,640,3]
//     final input = inputBuffer.reshape([1, 640, 640, 3]);

//     // ── Prepare output ──────────────────────────────────────────────────────
//     // INT8 output — shape [1, 8, 8400]
//     final outputBuffer = Uint8List(outShape.reduce((a, b) => a * b));
//     final output = outputBuffer.reshape(outShape);

//     // ── Run inference ────────────────────────────────────────────────────────
//     try {
//       interpreter.runForMultipleInputs([input], {0: output});
//     } catch (e) {
//       print('[Detector] Inference error: $e');
//       msg.replyPort.send(<Detection>[]);
//       continue;
//     }

//     // ── Parse output ─────────────────────────────────────────────────────────
//     // output shape: [1][8][8400]
//     // rows 0-3 = cx,cy,w,h in pixels (at 640 scale)
//     // rows 4-7 = class scores (ball, car, fallen, standing)
//     final rows = output[0]; // shape [8][8400]
//     const int   numBoxes       = 8400;
//     const double confThreshold = 0.40;

//     final detections = <Detection>[];
//     for (int b = 0; b < numBoxes; b++) {
//       // Dequantize class scores
//       double bestConf = 0;
//       int    bestCls  = -1;
//       for (int c = 4; c < 8; c++) {
//         final score = ((rows[c][b] as int) - zeroPoint) * scale;
//         if (score > bestConf) {
//           bestConf = score;
//           bestCls  = c - 4;
//         }
//       }
//       if (bestConf < confThreshold || bestCls < 0) continue;

//       // Dequantize coordinates
//       final cx = ((rows[0][b] as int) - zeroPoint) * scale / 640.0;
//       final cy = ((rows[1][b] as int) - zeroPoint) * scale / 640.0;
//       final w  = ((rows[2][b] as int) - zeroPoint) * scale / 640.0;
//       final h  = ((rows[3][b] as int) - zeroPoint) * scale / 640.0;

//       detections.add(Detection(
//         Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
//         bestCls,
//         bestConf,
//       ));
//     }

//     // ── NMS ──────────────────────────────────────────────────────────────────
//     msg.replyPort.send(_nms(detections));
//   }
// }

// List<Detection> _nms(List<Detection> dets, {double iouThreshold = 0.45}) {
//   dets.sort((a, b) => b.conf.compareTo(a.conf));
//   final kept = <Detection>[];
//   for (final d in dets) {
//     bool suppress = false;
//     for (final k in kept) {
//       if (k.classId == d.classId && _iou(d.box, k.box) > iouThreshold) {
//         suppress = true;
//         break;
//       }
//     }
//     if (!suppress) kept.add(d);
//   }
//   return kept;
// }

// double _iou(Rect a, Rect b) {
//   final ix = a.intersect(b);
//   if (ix.isEmpty) return 0.0;
//   final inter = ix.width * ix.height;
//   final union = a.width * a.height + b.width * b.height - inter;
//   return union <= 0 ? 0.0 : inter / union;
// }





// detector_debug.dart

// // detector_debug.dart — paste this over detector.dart temporarily
// // It prints EVERYTHING so you can see exactly what the model outputs.
// // Run the app, point it at the pins, then check the VS Code debug console.

// import 'dart:isolate';
// import 'dart:typed_data';
// import 'dart:ui' show Rect, Offset;
// import 'package:tflite_flutter/tflite_flutter.dart';

// class Detection {
//   final Rect   box;
//   final int    classId;
//   final double conf;
//   Detection(this.box, this.classId, this.conf);
// }

// class InferenceRequest {
//   final Uint8List rgbBytes;
//   final SendPort  replyPort;
//   InferenceRequest(this.rgbBytes, this.replyPort);
// }

// void detectorIsolate(SendPort mainPort) async {
//   final receivePort = ReceivePort();
//   mainPort.send(receivePort.sendPort);

//   late Interpreter interpreter;
//   try {
//     interpreter = await Interpreter.fromAsset(
//       'assets/model.tflite',
//       options: InterpreterOptions()..threads = 2,
//     );
//     interpreter.allocateTensors();
//   } catch (e) {
//     print('❌ [Detector] Model load FAILED: $e');
//     return;
//   }

//   // ── Print everything about the model ─────────────────────────────────────
//   final inTensor  = interpreter.getInputTensor(0);
//   final outTensor = interpreter.getOutputTensor(0);

//   print('✅ [Detector] Model loaded');
//   print('   Input  shape: ${inTensor.shape}');
//   print('   Input  type : ${inTensor.type}');
//   print('   Output shape: ${outTensor.shape}');
//   print('   Output type : ${outTensor.type}');
//   print('   Out scale   : ${outTensor.params.scale}');
//   print('   Out zeroPoint: ${outTensor.params.zeroPoint}');

//   final outShape    = outTensor.shape;    // e.g. [1, 8, 8400]
//   final outType     = outTensor.type;     // TfLiteType.uint8 or float32
//   final scale       = outTensor.params.scale     ?? 1.0;
//   final zeroPoint   = outTensor.params.zeroPoint ?? 0;
//   final isInt8      = outType.toString().contains('uint8') ||
//                       outType.toString().contains('int8');

//   int frameCount = 0;

//   await for (final msg in receivePort) {
//     if (msg is! InferenceRequest) continue;
//     frameCount++;

//     // ── Build input ─────────────────────────────────────────────────────────
//     dynamic input;
//     if (isInt8) {
//       input = msg.rgbBytes.reshape(inTensor.shape);
//     } else {
//       // float32 — normalise to [0,1]
//       final floats = Float32List(msg.rgbBytes.length);
//       for (int i = 0; i < msg.rgbBytes.length; i++) {
//         floats[i] = msg.rgbBytes[i] / 255.0;
//       }
//       input = floats.reshape(inTensor.shape);
//     }

//     // ── Build output buffer ──────────────────────────────────────────────────
//     dynamic outputBuffer;
//     final totalOut = outShape.reduce((a, b) => a * b);
//     if (isInt8) {
//       outputBuffer = Uint8List(totalOut).reshape(outShape);
//     } else {
//       outputBuffer = Float32List(totalOut).reshape(outShape);
//     }

//     // ── Run ──────────────────────────────────────────────────────────────────
//     try {
//       interpreter.runForMultipleInputs([input], {0: outputBuffer});
//     } catch (e) {
//       print('❌ [Detector] Inference error: $e');
//       msg.replyPort.send(<Detection>[]);
//       continue;
//     }

//     // ── Print raw output for the first 3 frames ──────────────────────────────
//     if (frameCount <= 3) {
//       final raw = outputBuffer[0]; // shape [8][8400] or similar
//       print('\n📊 [Frame $frameCount] Raw output sample:');
//       print('   outputBuffer[0] type: ${raw.runtimeType}');

//       // Print first row values (coords for first 10 boxes)
//       try {
//         final row0 = raw[0];
//         print('   row[0] (cx) first 10: ${List.generate(10, (i) => row0[i])}');
//         final row4 = raw[4];
//         print('   row[4] (cls0) first 10: ${List.generate(10, (i) => row4[i])}');
//         final row5 = raw[5];
//         print('   row[5] (cls1) first 10: ${List.generate(10, (i) => row5[i])}');

//         // Find the maximum score across all boxes to check if model is firing
//         double maxScore = 0;
//         int    maxBox   = 0;
//         int    maxCls   = 0;
//         final numRows = outShape[1]; // 8
//         final numBoxes = outShape[2]; // 8400
//         for (int c = 4; c < numRows; c++) {
//           for (int b = 0; b < numBoxes; b++) {
//             double v;
//             if (isInt8) {
//               v = ((raw[c][b] as int) - zeroPoint) * scale;
//             } else {
//               v = (raw[c][b] as double);
//             }
//             if (v > maxScore) { maxScore = v; maxBox = b; maxCls = c - 4; }
//           }
//         }
//         print('   🏆 Best box: idx=$maxBox class=$maxCls score=${maxScore.toStringAsFixed(4)}');
//         print('      cx=${raw[0][maxBox]}  cy=${raw[1][maxBox]}  w=${raw[2][maxBox]}  h=${raw[3][maxBox]}');

//         // Count how many boxes exceed each threshold
//         for (final thresh in [0.1, 0.2, 0.3, 0.4, 0.5]) {
//           int count = 0;
//           for (int c = 4; c < numRows; c++) {
//             for (int b = 0; b < numBoxes; b++) {
//               double v = isInt8
//                 ? ((raw[c][b] as int) - zeroPoint) * scale
//                 : (raw[c][b] as double);
//               if (v > thresh) count++;
//             }
//           }
//           print('   Boxes > $thresh: $count');
//         }
//       } catch (e) {
//         print('   ❌ Could not read output: $e');
//       }
//     }

//     // ── Parse detections (with very low threshold for debug) ─────────────────
//     const double debugThresh = 0.10;
//     final detections = <Detection>[];
//     final numRows   = outShape[1];
//     final numBoxes  = outShape[2];

//     for (int b = 0; b < numBoxes; b++) {
//       double bestConf = 0;
//       int    bestCls  = -1;
//       for (int c = 4; c < numRows; c++) {
//         double v = isInt8
//           ? ((outputBuffer[0][c][b] as int) - zeroPoint) * scale
//           : (outputBuffer[0][c][b] as double);
//         if (v > bestConf) { bestConf = v; bestCls = c - 4; }
//       }
//       if (bestConf < debugThresh || bestCls < 0) continue;

//       double cx, cy, w, h;
//       if (isInt8) {
//         cx = ((outputBuffer[0][0][b] as int) - zeroPoint) * scale / 640.0;
//         cy = ((outputBuffer[0][1][b] as int) - zeroPoint) * scale / 640.0;
//         w  = ((outputBuffer[0][2][b] as int) - zeroPoint) * scale / 640.0;
//         h  = ((outputBuffer[0][3][b] as int) - zeroPoint) * scale / 640.0;
//       } else {
//         cx = (outputBuffer[0][0][b] as double) / 640.0;
//         cy = (outputBuffer[0][1][b] as double) / 640.0;
//         w  = (outputBuffer[0][2][b] as double) / 640.0;
//         h  = (outputBuffer[0][3][b] as double) / 640.0;
//       }

//       detections.add(Detection(
//         Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
//         bestCls, bestConf,
//       ));
//     }

//     if (frameCount <= 5 || detections.isNotEmpty) {
//       print('🎯 [Frame $frameCount] Detections at thresh $debugThresh: ${detections.length}');
//       for (final d in detections.take(5)) {
//         print('   cls=${d.classId} conf=${d.conf.toStringAsFixed(2)} box=${d.box}');
//       }
//     }

//     msg.replyPort.send(_nms(detections));
//   }
// }

// List<Detection> _nms(List<Detection> dets, {double iouThreshold = 0.45}) {
//   dets.sort((a, b) => b.conf.compareTo(a.conf));
//   final kept = <Detection>[];
//   for (final d in dets) {
//     bool suppress = false;
//     for (final k in kept) {
//       if (k.classId == d.classId && _iou(d.box, k.box) > iouThreshold) {
//         suppress = true; break;
//       }
//     }
//     if (!suppress) kept.add(d);
//   }
//   return kept;
// }

// double _iou(Rect a, Rect b) {
//   final ix = a.intersect(b);
//   if (ix.isEmpty) return 0.0;
//   final inter = ix.width * ix.height;
//   final union = a.width * a.height + b.width * b.height - inter;
//   return union <= 0 ? 0.0 : inter / union;
// }





















// detector.dart
// Model facts (confirmed from quantize_export2.ipynb output):
//   Input:  [1, 640, 640, 3]  float32  (values 0.0–1.0)
//   Output: [1, 300, 6]       float32
//           each row = [cx, cy, w, h, confidence, class_id]
//           coords are in pixel space 0–640
//   NMS is baked in — output is already filtered, max 300 boxes

import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect, Offset;
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class Detection {
  final Rect   box;      // normalised [0..1]
  final int    classId;  // 0=ball 1=car 2=fallen 3=standing
  final double conf;
  Detection(this.box, this.classId, this.conf);
}

class InferenceRequest {
  final Uint8List rgbBytes;  // 640*640*3 raw uint8
  final SendPort  replyPort;
  InferenceRequest(this.rgbBytes, this.replyPort);
}

class _IsolateInit {
  final Uint8List modelBytes;
  final SendPort  mainSendPort;
  _IsolateInit(this.modelBytes, this.mainSendPort);
}

// ── Called from main thread ───────────────────────────────────────────────────
Future<SendPort> spawnDetectorIsolate() async {
  // rootBundle only works on the main thread — load here, pass bytes to isolate
  final data       = await rootBundle.load('assets/model.tflite');
  final modelBytes = data.buffer.asUint8List();
  print('[Main] model.tflite loaded: ${(modelBytes.length / 1e6).toStringAsFixed(1)} MB');

  final receivePort = ReceivePort();
  await Isolate.spawn(_isolateMain, _IsolateInit(modelBytes, receivePort.sendPort));

  final port = await receivePort.first as SendPort;
  print('[Main] detector isolate ready');
  return port;
}

// ── Isolate ───────────────────────────────────────────────────────────────────
void _isolateMain(_IsolateInit init) async {
  final myPort = ReceivePort();
  init.mainSendPort.send(myPort.sendPort);

  late Interpreter interp;
  try {
    interp = Interpreter.fromBuffer(
      init.modelBytes,
      options: InterpreterOptions()..threads = 4,
    );
    interp.allocateTensors();
  } catch (e) {
    print('[Isolate] ❌ interpreter init failed: $e');
    return;
  }

  // Confirm shapes at startup
  final inShape  = interp.getInputTensor(0).shape;   // [1,640,640,3]
  final outShape = interp.getOutputTensor(0).shape;  // [1,300,6]
  print('[Isolate] ✅ ready  in=$inShape  out=$outShape');

  // Pre-allocate reusable buffers
  final inputF32     = Float32List(1 * 640 * 640 * 3);
  final outputF32    = Float32List(1 * 300 * 6);

  await for (final msg in myPort) {
    if (msg is! InferenceRequest) continue;

    // ── Normalise input uint8 → float32 [0,1] ────────────────────────────────
    final bytes = msg.rgbBytes;
    for (int i = 0; i < bytes.length; i++) {
      inputF32[i] = bytes[i] / 255.0;
    }

    // Reshape as [1,640,640,3]
    final input  = inputF32.reshape(inShape);
    // Reshape output as [1,300,6]
    final output = outputF32.reshape(outShape);

    try {
      interp.runForMultipleInputs([input], {0: output});
    } catch (e) {
      print('[Isolate] ❌ inference error: $e');
      msg.replyPort.send(<Detection>[]);
      continue;
    }

    // ── Parse [1, 300, 6] ─────────────────────────────────────────────────────
    // output[0] = list of 300 rows, each row has 6 floats
    // row = [cx, cy, w, h, conf, class_id]  — cx/cy/w/h in pixels (0–640)
    const double confThresh = 0.40;
    final detections = <Detection>[];
    final rows = output[0]; // 300 rows

    for (int b = 0; b < 300; b++) {
      final conf = rows[b][4] as double;
      if (conf < confThresh) continue;

      final cx  = (rows[b][0] as double) / 640.0;
      final cy  = (rows[b][1] as double) / 640.0;
      final w   = (rows[b][2] as double) / 640.0;
      final h   = (rows[b][3] as double) / 640.0;
      final cls = (rows[b][5] as double).round().clamp(0, 3);

      detections.add(Detection(
        Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
        cls, conf,
      ));
    }

    print('[Isolate] detections: ${detections.length}');
    msg.replyPort.send(detections);
  }
}