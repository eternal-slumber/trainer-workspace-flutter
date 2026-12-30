import 'package:flutter/material.dart';

import '../data/workspace_repository.dart';
import 'subject_screens.dart';
import 'workspace_widgets.dart';

class SubjectListScreen extends StatefulWidget {
  const SubjectListScreen({
    super.key,
    required this.repository,
    required this.resource,
  });
  final WorkspaceRepository repository;
  final String resource;
  @override
  State<SubjectListScreen> createState() => _SubjectListScreenState();
}

class _SubjectListScreenState extends State<SubjectListScreen> {
  String _query = '';
  String get _resource => widget.resource;
  bool _archived = false;
  late final TextEditingController _search;
  @override
  void initState() {
    super.initState();
    final storage = PageStorage.maybeOf(context);
    final text =
        storage?.readState(context, identifier: '$_resource-query')
            as String? ??
        '';
    _query = text.trim();
    _archived =
        storage?.readState(context, identifier: '$_resource-archived')
            as bool? ??
        false;
    _search = TextEditingController(text: text);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RecordListPane(
    repository: widget.repository,
    resource: _resource,
    query: {'q': _query, 'archived': _archived ? '1' : '0'},
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          decoration: const InputDecoration(
            labelText: 'Поиск по имени',
            prefixIcon: Icon(Icons.search),
            counterText: '',
          ),
          maxLength: 100,
          onChanged: (value) {
            PageStorage.maybeOf(context)
                ?.writeState(context, value, identifier: '$_resource-query');
            setState(() => _query = value.trim());
          },
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Активные')),
            ButtonSegment(value: true, label: Text('Архив')),
          ],
          selected: {_archived},
          onSelectionChanged: (selection) {
            final value = selection.single;
            PageStorage.maybeOf(context)
                ?.writeState(context, value, identifier: '$_resource-archived');
            setState(() => _archived = value);
          },
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            final resource = _resource;
            final id = await openWorkspace<int>(
              context,
              SubjectEditorScreen(
                repository: widget.repository,
                resource: resource,
              ),
            );
            if (context.mounted) {
              widget.repository.refresh();
              if (id != null) {
                await openWorkspace(
                  context,
                  SubjectDetailScreen(
                    repository: widget.repository,
                    resource: resource,
                    id: id,
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.add),
          label: Text(
            _resource == 'trainees' ? 'Добавить клиента' : 'Добавить группу',
          ),
        ),
        const SizedBox(height: 12),
      ],
    ),
    emptyMessage: _query.isNotEmpty
        ? 'Никого не нашли'
        : _archived
        ? 'Архив пуст'
        : _resource == 'trainees'
        ? 'Клиентов пока нет'
        : 'Групп пока нет',
    itemBuilder: (context, item) => Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        title: Text(item['name'] as String),
        subtitle: Text(
          '${_resource == 'trainees' ? '' : '${item['sport_type']} · ${item['age_range']}\n'}${item['level']} · ${item['goal']}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openWorkspace(
          context,
          SubjectDetailScreen(
            repository: widget.repository,
            resource: _resource,
            id: item['id'] as int,
          ),
        ),
      ),
    ),
  );
}
