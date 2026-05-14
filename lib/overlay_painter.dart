// // overlay_painter.dart — draws bounding boxes, trail, and scoreboard

// import 'package:flutter/material.dart';
// import 'detector.dart';
// import 'tracker.dart';

// class OverlayPainter extends CustomPainter {
//   final List<Detection> detections;
//   final Map<int, int> fallenOrderMap; // index into fallen list → order number
//   final List<Offset?> trailPoints;
//   final int standingCount;
//   final int fallenCount;

//   OverlayPainter({
//     required this.detections,
//     required this.fallenOrderMap,
//     required this.trailPoints,
//     required this.standingCount,
//     required this.fallenCount,
//   });

//   static const _colorCar      = Color(0xFFFFAA00);
//   static const _colorStanding = Color(0xFF00DD44);
//   static const _colorFallen   = Color(0xFFFF3333);
//   static const _colorTrail    = Color(0xFF4488FF);

//   @override
//   void paint(Canvas canvas, Size size) {
//     _drawTrail(canvas, size);
//     _drawBoxes(canvas, size);
//     _drawScoreboard(canvas, size);
//   }

//   void _drawTrail(Canvas canvas, Size size) {
//     final paint = Paint()
//       ..color = _colorTrail
//       ..strokeCap = StrokeCap.round
//       ..style = PaintingStyle.stroke;

//     final pts = trailPoints;
//     for (int i = 1; i < pts.length; i++) {
//       if (pts[i] == null || pts[i - 1] == null) continue; // gap
//       final alpha = i / pts.length;
//       paint
//         ..color = _colorTrail.withOpacity(alpha * 0.85)
//         ..strokeWidth = (3 * alpha).clamp(0.5, 3.0);
//       canvas.drawLine(
//         Offset(pts[i - 1]!.dx * size.width, pts[i - 1]!.dy * size.height),
//         Offset(pts[i]!.dx    * size.width, pts[i]!.dy    * size.height),
//         paint,
//       );
//     }
//   }

//   void _drawBoxes(Canvas canvas, Size size) {
//     int fallenIdx = 0;
//     for (final det in detections) {
//       final r = Rect.fromLTWH(
//         det.box.left   * size.width,
//         det.box.top    * size.height,
//         det.box.width  * size.width,
//         det.box.height * size.height,
//       );

//       Color color;
//       String label;

//       switch (det.classId) {
//         case 1: // car
//           color = _colorCar;
//           label = 'Car';
//           break;
//         case 2: // fallen
//           color = _colorFallen;
//           final order = fallenOrderMap[fallenIdx] ?? 0;
//           label = 'Fallen #$order';
//           fallenIdx++;
//           break;
//         case 3: // standing
//           color = _colorStanding;
//           label = 'Standing';
//           break;
//         default:
//           color = Colors.white;
//           label = 'Unknown';
//       }

//       // Box
//       canvas.drawRRect(
//         RRect.fromRectAndRadius(r, const Radius.circular(4)),
//         Paint()
//           ..color = color.withOpacity(0.9)
//           ..style = PaintingStyle.stroke
//           ..strokeWidth = 2.0,
//       );

//       // Label background
//       final tp = TextPainter(
//         text: TextSpan(
//           text: label,
//           style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
//         ),
//         textDirection: TextDirection.ltr,
//       )..layout();

//       final labelRect = Rect.fromLTWH(
//         r.left, r.top - 22, tp.width + 8, 20,
//       );
//       canvas.drawRect(labelRect, Paint()..color = color.withOpacity(0.85));
//       tp.paint(canvas, Offset(r.left + 4, r.top - 21));
//     }
//   }

//   void _drawScoreboard(Canvas canvas, Size size) {
//     const w = 200.0, h = 80.0, pad = 12.0;
//     final bg = Rect.fromLTWH(10, 10, w, h);

//     canvas.drawRRect(
//       RRect.fromRectAndRadius(bg, const Radius.circular(10)),
//       Paint()..color = Colors.black.withOpacity(0.55),
//     );

//     _drawText(canvas, 'Standing : $standingCount', Offset(10 + pad, 10 + pad),
//         _colorStanding, 16);
//     _drawText(canvas, 'Fallen   : $fallenCount', Offset(10 + pad, 10 + pad + 30),
//         _colorFallen, 16);
//   }

//   void _drawText(Canvas canvas, String text, Offset offset, Color color, double fontSize) {
//     TextPainter(
//       text: TextSpan(
//           text: text,
//           style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w600)),
//       textDirection: TextDirection.ltr,
//     )
//       ..layout()
//       ..paint(canvas, offset);
//   }

//   @override
//   bool shouldRepaint(OverlayPainter old) => true;
// }













// overlay_painter.dart
import 'package:flutter/material.dart';
import 'detector.dart';
import 'tracker.dart';

class OverlayPainter extends CustomPainter {
  final List<Detection>  detections;
  final Map<int, int>    fallenOrderMap;
  final List<Offset?>    trailPoints;
  final int              standingCount;
  final int              fallenCount;
  final List<String>     timestamps; // e.g. ["Pin #1  00:05.2", ...]

  const OverlayPainter({
    required this.detections,
    required this.fallenOrderMap,
    required this.trailPoints,
    required this.standingCount,
    required this.fallenCount,
    required this.timestamps,
  });

  static const _colorCar      = Color(0xFFFFAA00);
  static const _colorStanding = Color(0xFF00DD44);
  static const _colorFallen   = Color(0xFFFF3333);
  static const _colorPending  = Color(0xFFFF8800);
  static const _colorTrail    = Color(0xFF4488FF);

  @override
  void paint(Canvas canvas, Size size) {
    _drawTrail(canvas, size);
    _drawBoxes(canvas, size);
    _drawScoreboard(canvas, size);
    _drawTimestampPanel(canvas, size);
  }

  // ── Trail ─────────────────────────────────────────────────────────────────
  void _drawTrail(Canvas canvas, Size size) {
    final paint = Paint()..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    final pts   = trailPoints;
    for (int i = 1; i < pts.length; i++) {
      if (pts[i] == null || pts[i - 1] == null) continue;
      final alpha = i / pts.length;
      paint
        ..color       = _colorTrail.withOpacity(alpha * 0.85)
        ..strokeWidth = (3 * alpha).clamp(0.5, 3.0);
      canvas.drawLine(
        Offset(pts[i-1]!.dx * size.width,  pts[i-1]!.dy * size.height),
        Offset(pts[i]!.dx   * size.width,  pts[i]!.dy   * size.height),
        paint,
      );
    }
  }

  // ── Bounding boxes ────────────────────────────────────────────────────────
  void _drawBoxes(Canvas canvas, Size size) {
    int fallenIdx = 0;
    for (final det in detections) {
      final r = Rect.fromLTWH(
        det.box.left   * size.width,
        det.box.top    * size.height,
        det.box.width  * size.width,
        det.box.height * size.height,
      );

      Color  color;
      String label;

      switch (det.classId) {
        case 1:
          color = _colorCar;
          label = 'Car';
          break;
        case 2:
          color = _colorFallen;
          final order = fallenOrderMap[fallenIdx];
          label = order != null ? 'Fallen #$order' : '...';
          color = order != null ? _colorFallen : _colorPending;
          fallenIdx++;
          break;
        case 3:
          color = _colorStanding;
          label = 'Standing';
          break;
        default:
          color = Colors.white;
          label = 'Unknown';
      }

      // Box
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(4)),
        Paint()
          ..color       = color.withOpacity(0.9)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );

      // Label background + text
      final tp = TextPainter(
        text: TextSpan(
          text:  label,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      canvas.drawRect(
        Rect.fromLTWH(r.left, r.top - 20, tp.width + 8, 19),
        Paint()..color = color.withOpacity(0.85),
      );
      tp.paint(canvas, Offset(r.left + 4, r.top - 19));
    }
  }

  // ── Scoreboard (top-left) ─────────────────────────────────────────────────
  void _drawScoreboard(Canvas canvas, Size size) {
    final bg = RRect.fromRectAndRadius(
      const Rect.fromLTWH(10, 10, 200, 80),
      const Radius.circular(10),
    );
    canvas.drawRRect(bg, Paint()..color = Colors.black.withOpacity(0.55));
    _text(canvas, 'Standing : $standingCount', const Offset(22, 22), _colorStanding, 15);
    _text(canvas, 'Fallen   : $fallenCount',   const Offset(22, 50), _colorFallen,   15);
  }

  // ── Timestamp panel (bottom-right) ────────────────────────────────────────
  void _drawTimestampPanel(Canvas canvas, Size size) {
    if (timestamps.isEmpty) return;

    const lineH  = 24.0;
    const padH   = 10.0;
    const padV   = 8.0;
    const panelW = 210.0;
    final panelH = padV * 2 + lineH * timestamps.length;

    final left   = size.width  - panelW - 10;
    final top    = size.height - panelH - 10;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, panelW, panelH),
        const Radius.circular(10),
      ),
      Paint()..color = Colors.black.withOpacity(0.55),
    );

    for (int i = 0; i < timestamps.length; i++) {
      _text(
        canvas,
        timestamps[i],
        Offset(left + padH, top + padV + lineH * i + 4),
        _colorFallen,
        13,
      );
    }
  }

  void _text(Canvas canvas, String text, Offset offset, Color color, double size) {
    TextPainter(
      text: TextSpan(
        text:  text,
        style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )
      ..layout()
      ..paint(canvas, offset);
  }

  @override
  bool shouldRepaint(OverlayPainter old) => true;
}