import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/gesture_number_input.dart';

typedef GestureNumberResult = ({int? value, bool keyboard});

class GestureNumberScreen extends StatefulWidget {
  const GestureNumberScreen({
    super.key,
    required this.label,
    required this.validator,
    this.initialValue = '',
    this.maxDigits = 4,
    this.optional = false,
  });
  final String label, initialValue;
  final int maxDigits;
  final bool optional;
  final String? Function(String) validator;
  @override
  State<GestureNumberScreen> createState() => _GestureNumberScreenState();
}

class _GestureNumberScreenState extends State<GestureNumberScreen> {
  late final _input = GestureNumberInput(
    maxDigits: widget.maxDigits,
    validator: widget.validator,
    initialValue: widget.initialValue,
  );
  int _revision = 0;
  bool _finished = false;
  String? _nativeError, _notice, _library;
  void _exit(GestureNumberResult result) {
    if (_finished || ModalRoute.of(context)?.isCurrent != true) return;
    _finished = true;
    Navigator.pop(context, result);
  }

  void _accept() {
    if (_finished || ModalRoute.of(context)?.isCurrent != true) return;
    final value = _input.accept();
    if (value != null) {
      _exit((value: value, keyboard: false));
    } else {
      setState(() {});
    }
  }

  void _prediction(Object? value) {
    if (!mounted || _finished || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    bool submit = false;
    setState(() {
      submit = _input.recognize(value);
      _notice = null;
    });
    if (submit) _accept();
  }

  void _edit(VoidCallback action) => setState(() {
    action();
    _revision++;
    _notice = null;
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ввод жестами'),
      actions: [
        IconButton(
          tooltip: 'Клавиатура',
          onPressed: () => _exit((value: null, keyboard: true)),
          icon: const Icon(Icons.keyboard_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Активное поле: ${widget.label}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Загружено значение только этого поля. S и «Принять» применяют число. До ${widget.maxDigits} цифр.',
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              'Число: ${_input.buffer.isEmpty ? 'пусто' : _input.buffer}',
              key: const Key('gesture_number_buffer'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 12),
          if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb)
            SizedBox(
              height: 220,
              child: _NumberCanvas(
                revision: _revision,
                onPrediction: _prediction,
                onInfo: (info) {
                  if (mounted) {
                    setState(() {
                      _nativeError = info.$1;
                      _library = info.$2;
                    });
                  }
                },
                onReset: () {
                  if (mounted) {
                    setState(
                      () => _notice =
                          'Незаконченный рисунок очищен. Число сохранено.',
                    );
                  }
                },
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Рисование доступно на Android. Используйте клавиатуру.',
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Символ: ${_input.symbol ?? 'не распознан'}${_input.score == null ? '' : ' · score ${_input.score!.toStringAsFixed(2)}'}',
          ),
          Semantics(
            liveRegion: true,
            child: Text(
              _nativeError ?? _notice ?? _input.message,
              key: const Key('gesture_number_feedback'),
            ),
          ),
          if (_library != null) Text(_library!),
          const Text(
            'Рисуйте одним штрихом, как в образцах. Точка — начало, стрелка — направление. Число сохранится при повороте; незаконченный рисунок можно нарисовать заново.',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _edit(_input.backspace),
                child: const Text('Стереть цифру'),
              ),
              OutlinedButton(
                onPressed: () => _edit(_input.clear),
                child: const Text('Очистить'),
              ),
              if (widget.optional)
                OutlinedButton(
                  onPressed: () => _exit((value: null, keyboard: false)),
                  child: const Text('Не указано'),
                ),
              OutlinedButton(
                onPressed: () => _exit((value: null, keyboard: true)),
                child: const Text('Клавиатура'),
              ),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const _NumberGuide(),
                ),
                child: const Text('Образцы 0–9 и S'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _accept, child: const Text('Принять')),
        ],
      ),
    ),
  );
}

class _NumberCanvas extends StatefulWidget {
  const _NumberCanvas({
    required this.revision,
    required this.onPrediction,
    required this.onInfo,
    required this.onReset,
  });
  final int revision;
  final ValueChanged<Object?> onPrediction;
  final ValueChanged<(String?, String?)> onInfo;
  final VoidCallback onReset;
  @override
  State<_NumberCanvas> createState() => _NumberCanvasState();
}

class _NumberCanvasState extends State<_NumberCanvas> {
  MethodChannel? _channel;
  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('trainer_workspace/number_gestures/$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'prediction' &&
            call.arguments is Map &&
            (call.arguments as Map)['revision'] == widget.revision) {
          widget.onPrediction(call.arguments);
        }
        if (call.method == 'canvasReset') widget.onReset();
      });
    _info();
    _clear();
  }

  Future<void> _info() async {
    try {
      final info = await _channel!.invokeMapMethod<String, dynamic>('info');
      final samples = info?['samples'];
      final names = [for (var i = 0; i <= 9; i++) 'digit_$i', 'submit'];
      if (info?['ready'] != true ||
          samples is! Map ||
          !names.every((name) => samples[name] is int && samples[name] >= 3)) {
        if (mounted) {
          widget.onInfo((
            'Не удалось загрузить библиотеку цифр. Используйте клавиатуру.',
            null,
          ));
        }
      } else if (mounted) {
        widget.onInfo((
          null,
          'Библиотека: 11 символов, ${names.fold<int>(0, (sum, name) => sum + (samples[name] as int))} образца.',
        ));
      }
    } on PlatformException {
      if (mounted) {
        widget.onInfo(('Библиотека недоступна. Используйте клавиатуру.', null));
      }
    } on MissingPluginException {
      if (mounted) {
        widget.onInfo((
          'Обновите приложение или используйте клавиатуру.',
          null,
        ));
      }
    }
  }

  Future<void> _clear() async {
    try {
      await _channel?.invokeMethod<void>('clear', widget.revision);
    } on PlatformException {
      if (mounted) {
        widget.onInfo((
          'Не удалось очистить холст. Используйте клавиатуру.',
          null,
        ));
      }
    } on MissingPluginException {
      if (mounted) {
        widget.onInfo((
          'Область рисования недоступна. Используйте клавиатуру.',
          null,
        ));
      }
    }
  }

  @override
  void didUpdateWidget(_NumberCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _clear();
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
      viewType: 'trainer_workspace/number_gestures',
      creationParams: {'revision': widget.revision},
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _created,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    ),
  );
}

class _NumberGuide extends StatefulWidget {
  const _NumberGuide();
  @override
  State<_NumberGuide> createState() => _NumberGuideState();
}

class _NumberGuideState extends State<_NumberGuide> {
  late final _data = rootBundle
      .loadString('assets/gestures/numbers.json')
      .then((value) => jsonDecode(value) as Map<String, dynamic>);
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Один символ — один штрих'),
    content: SizedBox(
      width: 420,
      height: 400,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'Не удалось открыть образцы. Используйте клавиатуру.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return GridView.count(
            shrinkWrap: true,
            crossAxisCount: 3,
            childAspectRatio: .7,
            children: [
              for (final entry in snapshot.requireData.entries)
                Semantics(
                  image: true,
                  label:
                      'Образец ${entry.key == 'submit' ? 'S' : entry.key.substring(6)}',
                  child: Column(
                    children: [
                      Expanded(
                        child: CustomPaint(
                          size: const Size(100, 100),
                          painter: _StrokeGuide(entry.value as List),
                        ),
                      ),
                      Text(
                        entry.key == 'submit' ? 'S' : entry.key.substring(6),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Закрыть'),
      ),
    ],
  );
}

class _StrokeGuide extends CustomPainter {
  const _StrokeGuide(this.points);
  final List points;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final path = Path()
      ..moveTo(
        (points.first[0] as num).toDouble(),
        (points.first[1] as num).toDouble(),
      );
    for (final p in points.skip(1)) {
      path.lineTo((p[0] as num).toDouble(), (p[1] as num).toDouble());
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF1B1B18)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    final start = Offset(
      (points.first[0] as num).toDouble(),
      (points.first[1] as num).toDouble(),
    );
    final next = Offset(
      (points[1][0] as num).toDouble(),
      (points[1][1] as num).toDouble(),
    );
    final direction = (next - start) / (next - start).distance;
    final end = start + direction * 15;
    final side = Offset(-direction.dy, direction.dx) * 4;
    final arrow = Paint()
      ..color = const Color(0xFFF53003)
      ..strokeWidth = 3;
    canvas.drawCircle(start, 4, arrow);
    canvas.drawLine(start, end, arrow);
    canvas.drawLine(end, end - direction * 6 + side, arrow);
    canvas.drawLine(end, end - direction * 6 - side, arrow);
  }

  @override
  bool shouldRepaint(_StrokeGuide oldDelegate) => oldDelegate.points != points;
}
