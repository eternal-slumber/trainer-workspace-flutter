import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../number_gestures/presentation/gesture_number_screen.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';

class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, this.title, required this.description});
  final String? title;
  final String description;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(
              title!,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall),
  );
}

Future<T?> openWorkspace<T>(
  BuildContext context,
  Widget screen, {
  String? routeName,
}) async {
  if (ModalRoute.of(context)?.isCurrent != true) return null;
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      settings: RouteSettings(name: routeName),
      builder: (_) => screen,
    ),
  );
}

Widget recordField(String label, Object? value) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(
        value == null || value.toString().trim().isEmpty
            ? 'Не указано'
            : value is List
            ? value.join(', ')
            : value.toString(),
      ),
    ],
  ),
);

Widget errorMessage(String message) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 12),
  child: Semantics(
    liveRegion: true,
    child: Builder(
      builder: (context) => Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  ),
);

Widget editorBody(Widget child) => SafeArea(
  child: Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: child,
      ),
    ),
  ),
);

class DraftInput extends StatefulWidget {
  const DraftInput({
    super.key,
    required this.field,
    required this.label,
    required this.values,
    required this.limit,
    this.required = false,
    this.min,
    this.max,
    this.enabled = true,
    this.errors = const {},
    this.onChanged,
    this.gestureInput = false,
  });
  final String field, label;
  final Map<String, String> values, errors;
  final int limit;
  final int? min, max;
  final bool required, enabled;
  final bool gestureInput;
  final VoidCallback? onChanged;
  @override
  State<DraftInput> createState() => _DraftInputState();
}

class _DraftInputState extends State<DraftInput> {
  late final _controller = TextEditingController(
    text: widget.values[widget.field] ?? '',
  );
  final _focus = FocusNode();
  Route<GestureNumberResult>? _gestureRoute;
  NavigatorState? _gestureNavigator;
  String? _validate(String? value) => widget.min == null
      ? textError(value, widget.limit, required: widget.required)
      : numberError(value, widget.min!, widget.max!, required: widget.required);
  @override
  void didUpdateWidget(DraftInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.values[widget.field] ?? '';
    if (_controller.text != value) _controller.text = value;
  }

  @override
  void dispose() {
    final route = _gestureRoute, navigator = _gestureNavigator;
    if (route != null && navigator != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted && route.isActive) navigator.removeRoute(route);
      });
    }
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _gesture() async {
    if (!widget.enabled || ModalRoute.of(context)?.isCurrent != true) return;
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    final route = MaterialPageRoute<GestureNumberResult>(
      builder: (_) => GestureNumberScreen(
        label: widget.label,
        initialValue: _controller.text,
        optional: !widget.required,
        validator: _validate,
      ),
    );
    _gestureRoute = route;
    _gestureNavigator = navigator;
    GestureNumberResult? result;
    try {
      result = await navigator.push(route);
    } finally {
      _gestureRoute = null;
      _gestureNavigator = null;
    }
    if (!mounted || !widget.enabled || result == null) return;
    if (result.keyboard) {
      _focus.requestFocus();
      return;
    }
    if (result.value == null && widget.required) return;
    final text = result.value?.toString() ?? '';
    if (_validate(text) != null) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    widget.values[widget.field] = text;
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey(widget.field),
      controller: _controller,
      focusNode: _focus,
      enabled: widget.enabled,
      keyboardType: widget.min == null
          ? TextInputType.multiline
          : TextInputType.number,
      minLines: widget.min == null && widget.limit >= 5000 ? 2 : 1,
      maxLines: widget.min == null && widget.limit >= 5000 ? 4 : 1,
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.errors[widget.field],
        suffixIcon: widget.gestureInput && widget.min != null
            ? IconButton(
                tooltip: 'Ввести жестами: ${widget.label}',
                onPressed: widget.enabled ? _gesture : null,
                icon: const Icon(Icons.draw_outlined),
              )
            : null,
      ),
      onChanged: (value) {
        widget.values[widget.field] = value;
        widget.onChanged?.call();
      },
      validator: _validate,
    ),
  );
}

class RecordView extends StatefulWidget {
  const RecordView({
    super.key,
    required this.repository,
    required this.resource,
    required this.id,
    required this.builder,
  });
  final WorkspaceRepository repository;
  final String resource;
  final int id;
  final Widget Function(BuildContext, Map<String, dynamic>) builder;
  @override
  State<RecordView> createState() => _RecordViewState();
}

class _RecordViewState extends State<RecordView> {
  Future<Map<String, dynamic>>? _future;
  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_reload);
  }

  void _reload() {
    if (mounted) setState(() => _future = null);
  }

  @override
  void dispose() {
    widget.repository.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _future ??= widget.repository.record(widget.resource, widget.id),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Загружаем запись'),
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        return editorBody(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              errorMessage(
                error is ApiError
                    ? error.message
                    : 'Не удалось загрузить запись.',
              ),
              OutlinedButton(
                onPressed: _reload,
                child: const Text('Повторить'),
              ),
            ],
          ),
        );
      }
      return widget.builder(context, snapshot.requireData);
    },
  );
}

class RecordListPane extends StatefulWidget {
  const RecordListPane({
    super.key,
    required this.repository,
    required this.resource,
    required this.header,
    required this.itemBuilder,
    this.query = const {},
    this.allPages = false,
    this.headerBuilder,
    this.emptyMessage = 'Нет записей по выбранным условиям.',
  });
  final WorkspaceRepository repository;
  final String resource;
  final Widget header;
  final Map<String, String> query;
  final bool allPages;
  final Widget Function(List<Map<String, dynamic>>, bool)? headerBuilder;
  final String emptyMessage;
  final Widget Function(BuildContext, Map<String, dynamic>) itemBuilder;
  @override
  State<RecordListPane> createState() => _RecordListPaneState();
}

class _RecordListPaneState extends State<RecordListPane> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true, _more = false;
  int _page = 0, _last = 1, _request = 0;
  ApiError? _error;
  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_reload);
    _reload();
  }

  @override
  void didUpdateWidget(RecordListPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resource != widget.resource ||
        !mapEquals(oldWidget.query, widget.query)) {
      _reload();
    }
  }

  Future<void> _reload() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _more = false;
      _error = null;
      _items = [];
      _page = 0;
      _last = 1;
    });
    try {
      final result = widget.allPages
          ? WorkspacePage(
              await widget.repository.all(widget.resource, query: widget.query),
              1,
              1,
            )
          : await widget.repository.page(widget.resource, query: widget.query);
      if (mounted && request == _request) {
        setState(() {
          _items = result.items;
          _page = result.page;
          _last = result.lastPage;
        });
      }
    } on ApiError catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _next() async {
    if (_more || _loading || _page >= _last) return;
    final request = _request;
    setState(() {
      _more = true;
      _error = null;
    });
    try {
      final result = await widget.repository.page(
        widget.resource,
        query: widget.query,
        page: _page + 1,
      );
      if (mounted && request == _request) {
        setState(() {
          final ids = _items.map((v) => v['id']).toSet();
          _items = [..._items, ...result.items.where((v) => ids.add(v['id']))];
          _page = result.page;
          _last = result.lastPage;
        });
      }
    } on ApiError catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _more = false);
    }
  }

  @override
  void dispose() {
    _request++;
    widget.repository.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _reload,
    child: ListView.builder(
      key: PageStorageKey('records:${widget.resource}'),
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _items.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return widget.headerBuilder?.call(_items, _loading) ?? widget.header;
        }
        if (index <= _items.length) {
          return widget.itemBuilder(context, _items[index - 1]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loading || _more)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!_loading && _error == null && _items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(widget.emptyMessage),
              ),
            if (_error != null) errorMessage(_error!.message),
            if (!_loading && !_more && (_page < _last || _error != null))
              OutlinedButton(
                onPressed: _items.isEmpty ? _reload : _next,
                child: Text(_error == null ? 'Ещё' : 'Повторить'),
              ),
          ],
        );
      },
    ),
  );
}

class OperationButton extends StatefulWidget {
  const OperationButton({
    super.key,
    required this.label,
    required this.run,
    this.confirm,
  });
  final String label;
  final Future<void> Function() run;
  final String? confirm;
  @override
  State<OperationButton> createState() => _OperationButtonState();
}

class _OperationButtonState extends State<OperationButton> {
  bool _busy = false;
  String? _error;
  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.confirm != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(widget.label),
            content: Text(widget.confirm!),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(widget.label),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      await widget.run();
    } on ApiError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          onPressed: _busy ? null : _run,
          child: Text(_busy ? 'Выполняем…' : widget.label),
        ),
        if (_error != null) errorMessage(_error!),
      ],
    ),
  );
}

Widget uncertainMessage(BuildContext context) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    errorMessage(
      'Результат отправки неизвестен. Сервер мог сохранить запись. Перед новым запросом проверьте список или карточку.',
    ),
    OutlinedButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Вернуться и обновить'),
    ),
  ],
);
