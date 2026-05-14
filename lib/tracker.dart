// // tracker.dart — pin fall order + car trail
// // Pure Dart, no external dependencies.

// import 'dart:collection';
// import 'dart:ui';
// import 'detector.dart';

// // ── Car trail ────────────────────────────────────────────────────────────────
// class CarTrail {
//   static const int maxLen     = 50;
//   static const double maxJump = 0.15; // fraction of frame width

//   final _points = ListQueue<Offset?>(); // null = gap marker

//   void update(Offset? carCenter) {
//     if (carCenter == null) {
//       // Car not detected this frame — break the trail
//       if (_points.isNotEmpty && _points.last != null) {
//         _add(null);
//       }
//       return;
//     }

//     // Check for big jump (car reappeared far away)
//     if (_points.isNotEmpty && _points.last != null) {
//       final last = _points.last!;
//       final dx = (carCenter.dx - last.dx).abs();
//       final dy = (carCenter.dy - last.dy).abs();
//       if (dx > maxJump || dy > maxJump) {
//         _add(null); // insert gap
//       }
//     }
//     _add(carCenter);
//   }

//   void _add(Offset? pt) {
//     _points.addLast(pt);
//     if (_points.length > maxLen) _points.removeFirst();
//   }

//   List<Offset?> get points => _points.toList();
//   void reset() => _points.clear();
// }

// // ── Pin fall order tracker ────────────────────────────────────────────────────
// class PinTracker {
//   static const int gridSize = 40;   // pixels at 640-wide — ~6% of frame
//   static const int maxPins  = 10;

//   final _fallenPins = <String, int>{};  // posKey → fall number
//   int _fallCounter = 0;

//   // Call each frame with the list of fallen pin detections (normalised coords)
//   // Returns a map from detection index → fall number label
//   Map<int, int> update(List<Detection> fallenDetections, Size frameSize) {
//     final result = <int, int>{};
//     for (int i = 0; i < fallenDetections.length; i++) {
//       final d   = fallenDetections[i];
//       final key = _posKey(d.box.center, frameSize);
//       if (!_fallenPins.containsKey(key) && _fallCounter < maxPins) {
//         _fallCounter++;
//         _fallenPins[key] = _fallCounter;
//       }
//       final order = _fallenPins[key];
//       if (order != null) result[i] = order;
//     }
//     return result;
//   }

//   String _posKey(Offset center, Size frameSize) {
//     // Snap to grid in pixel space
//     final px = (center.dx * frameSize.width)  ~/ gridSize;
//     final py = (center.dy * frameSize.height) ~/ gridSize;
//     return '$px,$py';
//   }

//   void reset() {
//     _fallenPins.clear();
//     _fallCounter = 0;
//   }

//   int get fallenCount => _fallCounter;
// }

















// tracker.dart
import 'dart:collection';
import 'dart:math';
import 'dart:ui';
import 'detector.dart';

// ── Car trail ─────────────────────────────────────────────────────────────────
class CarTrail {
  static const int    maxLen  = 50;
  static const double maxJump = 0.15; // normalised coords

  final _points = ListQueue<Offset?>();

  void update(Offset? carCenter) {
    if (carCenter == null) {
      if (_points.isNotEmpty && _points.last != null) _add(null);
      return;
    }
    if (_points.isNotEmpty && _points.last != null) {
      final last = _points.last!;
      final dx = (carCenter.dx - last.dx).abs();
      final dy = (carCenter.dy - last.dy).abs();
      if (dx > maxJump || dy > maxJump) _add(null);
    }
    _add(carCenter);
  }

  void _add(Offset? pt) {
    _points.addLast(pt);
    if (_points.length > maxLen) _points.removeFirst();
  }

  List<Offset?> get points => _points.toList();
  void reset() => _points.clear();
}

// ── Fallen pin entry ──────────────────────────────────────────────────────────
class _FallenPin {
  Offset center;
  final int order;
  final String timestamp;
  _FallenPin(this.center, this.order, this.timestamp);
}

// ── Candidate (not yet confirmed) ────────────────────────────────────────────
class _Candidate {
  Offset center;
  int framesSeen;
  _Candidate(this.center, this.framesSeen);
}

// ── Pin tracker ───────────────────────────────────────────────────────────────
class PinTracker {
  static const double matchDist     = 0.08;  // normalised — ~50px at 640
  static const int    confirmFrames = 5;     // frames before counting
  static const int    maxPins       = 10;

  final _confirmed  = <_FallenPin>[];
  final _candidates = <_Candidate>[];
  int   _fallCount  = 0;
  int   _frameIdx   = 0;

  // Returns map: index-in-fallenDetections → fall order number
  Map<int, int> update(List<Detection> fallenDets) {
    _frameIdx++;
    final result     = <int, int>{};
    final candSeen   = List<bool>.filled(_candidates.length, false);

    for (int i = 0; i < fallenDets.length; i++) {
      final center = fallenDets[i].box.center;

      // 1 — already confirmed?
      final ci = _nearestConfirmed(center);
      if (ci != null) {
        _confirmed[ci].center = center;
        result[i] = _confirmed[ci].order;
        continue;
      }

      // 2 — match to candidate
      final ki = _nearestCandidate(center);
      if (ki != null) {
        _candidates[ki].center = center;
        _candidates[ki].framesSeen++;
        candSeen[ki] = true;

        if (_candidates[ki].framesSeen >= confirmFrames) {
          // ✅ Promote to confirmed
          if (_fallCount < maxPins) {
            _fallCount++;
            final ts = _fmt(_frameIdx);
            _confirmed.add(_FallenPin(center, _fallCount, ts));
            result[i] = _fallCount;
          }
          _candidates.removeAt(ki);
          candSeen.removeAt(ki);
        }
      } else {
        // 3 — new candidate
        _candidates.add(_Candidate(center, 1));
        candSeen.add(true);
      }
    }

    // Remove candidates not seen this frame
    for (int i = candSeen.length - 1; i >= 0; i--) {
      if (!candSeen[i]) _candidates.removeAt(i);
    }

    return result;
  }

  int? _nearestConfirmed(Offset pt) {
    int? best; double bestD = matchDist;
    for (int i = 0; i < _confirmed.length; i++) {
      final d = _dist(pt, _confirmed[i].center);
      if (d < bestD) { bestD = d; best = i; }
    }
    return best;
  }

  int? _nearestCandidate(Offset pt) {
    int? best; double bestD = matchDist;
    for (int i = 0; i < _candidates.length; i++) {
      final d = _dist(pt, _candidates[i].center);
      if (d < bestD) { bestD = d; best = i; }
    }
    return best;
  }

  double _dist(Offset a, Offset b) {
    final dx = a.dx - b.dx;
    final dy = a.dy - b.dy;
    return sqrt(dx * dx + dy * dy);
  }

  String _fmt(int frame) {
    // Approximate timestamp — caller can pass real FPS if needed
    const fps = 30.0;
    final total = frame / fps;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$m:$s';
  }

  List<String> get timestamps =>
      _confirmed.map((p) => 'Pin #${p.order}  ${p.timestamp}').toList();

  int  get fallenCount => _fallCount;
  void reset() {
    _confirmed.clear();
    _candidates.clear();
    _fallCount = 0;
    _frameIdx  = 0;
  }
}