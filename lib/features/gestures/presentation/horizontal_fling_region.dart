import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum FlingDirection { next, previous }

class FlingThresholds {
  const FlingThresholds({
    this.distance = 48,
    this.velocity = kMinFlingVelocity,
    this.maxVelocity = kMaxFlingVelocity,
  });
  final double distance, velocity, maxVelocity;
  static final Future<FlingThresholds> platform = _load();
  static Future<FlingThresholds> _load() async {
    try {
      final raw = await const MethodChannel('trainer_workspace/gestures/config')
          .invokeMapMethod<String, dynamic>('get');
      if (raw != null &&
          ['distance', 'velocity', 'maxVelocity'].every(
            (key) =>
                raw[key] is num && (raw[key] as num).isFinite && raw[key] > 0,
          )) {
        return FlingThresholds(
          distance: math.max(48, (raw['distance'] as num).toDouble()),
          velocity: math.max(
            kMinFlingVelocity,
            (raw['velocity'] as num).toDouble(),
          ),
          maxVelocity: math.max(
            kMinFlingVelocity,
            (raw['maxVelocity'] as num).toDouble(),
          ),
        );
      }
    } on MissingPluginException {
      /* Flutter thresholds on platforms without Android. */
    } on PlatformException {
      /* Keep the same button alternatives if configuration is unavailable. */
    }
    return const FlingThresholds();
  }

  FlingDirection? direction(Offset displacement, Offset speed) {
    if (![
          displacement.dx,
          displacement.dy,
          speed.dx,
          speed.dy,
        ].every((v) => v.isFinite) ||
        displacement.dx.abs() < distance ||
        displacement.dx.abs() <= displacement.dy.abs() ||
        speed.dx.abs() < velocity ||
        displacement.dx * speed.dx <= 0) {
      return null;
    }
    return displacement.dx < 0 ? FlingDirection.next : FlingDirection.previous;
  }
}

class HorizontalFlingRegion extends StatefulWidget {
  const HorizontalFlingRegion({
    super.key,
    required this.child,
    required this.next,
    required this.previous,
  });
  final Widget child;
  final VoidCallback next, previous;
  @override
  State<HorizontalFlingRegion> createState() => _HorizontalFlingRegionState();
}

class _HorizontalFlingRegionState extends State<HorizontalFlingRegion> {
  FlingThresholds _thresholds = const FlingThresholds();
  Offset? _origin, _position;
  @override
  void initState() {
    super.initState();
    FlingThresholds.platform.then((value) {
      if (mounted) {
        setState(() {
          _thresholds = value;
          _reset();
        });
      }
    });
  }

  void _reset() {
    _origin = null;
    _position = null;
  }

  void _end(DragEndDetails details) {
    final origin = _origin, position = _position;
    _reset();
    if (origin == null || position == null) return;
    switch (_thresholds.direction(
      position - origin,
      details.velocity.pixelsPerSecond,
    )) {
      case FlingDirection.next:
        widget.next();
      case FlingDirection.previous:
        widget.previous();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      HorizontalDragGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
            HorizontalDragGestureRecognizer.new,
            (recognizer) => recognizer
              ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
              ..dragStartBehavior = DragStartBehavior.down
              ..minFlingDistance = _thresholds.distance
              ..minFlingVelocity = _thresholds.velocity
              ..maxFlingVelocity = _thresholds.maxVelocity
              ..onDown = (details) {
                _origin = details.localPosition;
                _position = _origin;
              }
              ..onUpdate = (details) {
                _position = details.localPosition;
              }
              ..onEnd = _end
              ..onCancel = _reset,
          ),
    },
    child: widget.child,
  );
}
