import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'workspace_widgets.dart';

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});
  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  static const _colors = {
    'Красный': Color(0xFFFFCDD2),
    'Жёлтый': Color(0xFFFFF59D),
    'Зелёный': Color(0xFFC8E6C9),
  };
  String? _selected;
  Future<void> _choose() async {
    var draft = _selected ?? _colors.keys.first;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Выберите фон'),
          content: SingleChildScrollView(
            child: RadioGroup<String>(
              groupValue: draft,
              onChanged: (value) => update(() => draft = value!),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in _colors.entries)
                    RadioListTile<String>(
                      value: entry.key,
                      title: Text(entry.key),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, draft),
              child: const Text('Применить'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _selected = result);
    try {
      await const MethodChannel('trainer_workspace/toast')
          .invokeMethod<void>('show', result);
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result)));
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Оформление')),
    body: editorBody(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Цвет применяется к области предпросмотра.'),
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('background-preview'),
            padding: const EdgeInsets.all(32),
            color: _colors[_selected] ?? Colors.white,
            child: Text(
              _selected ?? 'Предпросмотр',
              style: const TextStyle(color: Color(0xFF1B1B18)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _choose, child: const Text('Выбрать фон')),
        ],
      ),
    ),
  );
}
