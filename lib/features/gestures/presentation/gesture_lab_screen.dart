import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/gesture_journal.dart';
import 'horizontal_fling_region.dart';

class GestureLabScreen extends StatefulWidget {
  const GestureLabScreen({super.key});
  @override
  State<GestureLabScreen> createState() => _GestureLabScreenState();
}

class _GestureLabScreenState extends State<GestureLabScreen> {
  final _journal = GestureJournal();
  bool _flingOnly = false;
  int _surfaceVersion = 0;
  String? _surfaceError;
  void _reset({bool? flingOnly}) => setState(() {
    _flingOnly = flingOnly ?? _flingOnly;
    _journal.clear();
    _surfaceVersion++;
    _surfaceError = null;
  });
  void _receive(Object? value) {
    if (_journal.add(value, flingOnly: _flingOnly)) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final events = _journal.events;
    return Scaffold(
      appBar: AppBar(title: const Text('Стандартные жесты')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(24),
          itemCount: events.length + 1,
          itemBuilder: (context, index) {
            if (index > 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(events[index - 1].description),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<bool>(
                  initialValue: _flingOnly,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Режим распознавания',
                  ),
                  items: const [
                    DropdownMenuItem(value: false, child: Text('Все события')),
                    DropdownMenuItem(value: true, child: Text('Только fling')),
                  ],
                  onChanged: (value) => _reset(flingOnly: value),
                ),
                const SizedBox(height: 16),
                Text(
                  _flingOnly
                      ? 'Быстро проведите пальцем по выделенной области. В журнале появится только fling.'
                      : 'В выделенной области: коснитесь, удерживайте, прокрутите, быстро проведите пальцем и коснитесь дважды.',
                ),
                const SizedBox(height: 12),
                if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb)
                  SizedBox(
                    height: 220,
                    child: _NativeGestureSurface(
                      flingOnly: _flingOnly,
                      generation: _surfaceVersion,
                      onEvent: _receive,
                      onError: (message) {
                        if (mounted) setState(() => _surfaceError = message);
                      },
                    ),
                  )
                else
                  const SizedBox(
                    height: 160,
                    child: Center(
                      child: Text('Откройте этот пример на Android.'),
                    ),
                  ),
                const SizedBox(height: 12),
                if (_surfaceError != null)
                  Text(
                    _surfaceError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const Text(
                  'Координаты и смещения — dp, скорость — dp/с. Движение попадает в журнал не чаще раза в 100 мс. Данные остаются в памяти этого экрана.',
                ),
                FutureBuilder<FlingThresholds>(
                  future: FlingThresholds.platform,
                  builder: (context, snapshot) {
                    final limits = snapshot.data ?? const FlingThresholds();
                    return Text(
                      'Горизонтальный переход: от ${limits.distance.toStringAsFixed(0)} dp, от ${limits.velocity.toStringAsFixed(0)} dp/с, горизонтальное смещение больше вертикального.',
                    );
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  events.isEmpty
                      ? 'Последнее событие: пока нет'
                      : 'Последнее событие: ${events.first.description}',
                  key: const Key('gesture_latest'),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _reset,
                  child: const Text('Очистить журнал'),
                ),
                Text(
                  'Журнал: ${events.length} / 30',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NativeGestureSurface extends StatefulWidget {
  const _NativeGestureSurface({
    required this.flingOnly,
    required this.generation,
    required this.onEvent,
    required this.onError,
  });
  final bool flingOnly;
  final int generation;
  final ValueChanged<Object?> onEvent;
  final ValueChanged<String> onError;
  @override
  State<_NativeGestureSurface> createState() => _NativeGestureSurfaceState();
}

class _NativeGestureSurfaceState extends State<_NativeGestureSurface> {
  MethodChannel? _channel;
  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('trainer_workspace/gestures/$id')
      ..setMethodCallHandler((call) async {
        if (mounted &&
            call.method == 'event' &&
            call.arguments is Map &&
            (call.arguments as Map)['generation'] == widget.generation) {
          widget.onEvent(call.arguments);
        }
      });
    _syncMode();
  }

  @override
  void didUpdateWidget(_NativeGestureSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation) _syncMode();
  }

  Future<void> _syncMode() async {
    final generation = widget.generation;
    try {
      await _channel?.invokeMethod<void>('setMode', {
        'mode': widget.flingOnly ? 'fling' : 'all',
        'generation': generation,
      });
    } on PlatformException {
      if (mounted && generation == widget.generation) {
        widget.onError(
          'Не удалось обновить область жестов. Закройте и откройте пример снова.',
        );
      }
    } on MissingPluginException {
      if (mounted && generation == widget.generation) {
        widget.onError('Область жестов недоступна. Перезапустите приложение.');
      }
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: AndroidView(
      viewType: 'trainer_workspace/gesture_surface',
      creationParams: {
        'mode': widget.flingOnly ? 'fling' : 'all',
        'generation': widget.generation,
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _created,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    ),
  );
}
