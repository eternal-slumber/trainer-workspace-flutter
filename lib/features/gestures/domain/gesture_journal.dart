const gestureCallbacks = {
  'onDown',
  'onShowPress',
  'onSingleTapUp',
  'onScroll',
  'onLongPress',
  'onFling',
  'onSingleTapConfirmed',
  'onDoubleTap',
  'onDoubleTapEvent',
};

class GestureSample {
  GestureSample._(this.name, this.time, this.values, this.phase);
  final String name;
  final DateTime time;
  final Map<String, double> values;
  final String? phase;

  static GestureSample? fromPlatform(Object? raw) {
    if (raw is! Map ||
        !gestureCallbacks.contains(raw['name']) ||
        raw['time'] is! int) {
      return null;
    }
    final values = <String, double>{};
    for (final key in ['x', 'y', 'dx', 'dy', 'vx', 'vy']) {
      final value = raw[key];
      if (value == null && key != 'x' && key != 'y') continue;
      if (value is! num || !value.isFinite) return null;
      values[key] = value.toDouble();
    }
    try {
      return GestureSample._(
        raw['name'] as String,
        DateTime.fromMillisecondsSinceEpoch(raw['time'] as int),
        Map.unmodifiable(values),
        raw['phase'] is String ? raw['phase'] as String : null,
      );
    } on RangeError {
      return null;
    }
  }

  String get description {
    String two(int value) => '$value'.padLeft(2, '0');
    final stamp =
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.${time.millisecond.toString().padLeft(3, '0')}';
    return '$name · $stamp${phase == null ? '' : ' · $phase'}\n${values.entries.map((e) => '${e.key}=${e.value.toStringAsFixed(1)}').join(' · ')}';
  }
}

class GestureJournal {
  final _events = <GestureSample>[];
  List<GestureSample> get events => List.unmodifiable(_events);
  void clear() => _events.clear();
  bool add(Object? raw, {required bool flingOnly}) {
    final event = GestureSample.fromPlatform(raw);
    if (event == null || flingOnly && event.name != 'onFling') return false;
    _events.insert(0, event);
    if (_events.length > 30) _events.removeLast();
    return true;
  }
}
