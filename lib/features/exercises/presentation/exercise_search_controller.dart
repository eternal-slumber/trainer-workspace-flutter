import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../data/exercise_repository.dart';

class ExerciseSearchController extends ChangeNotifier {
  ExerciseSearchController(this.repository) {
    repository.addListener(_refresh);
  }
  void _refresh() => search(query);
  final ExerciseRepository repository;
  List<Exercise> items = [];
  String query = '';
  ApiError? error;
  bool loading = false, loadingMore = false, hasMore = false;
  int _page = 0, _request = 0;
  bool _disposed = false;

  Future<void> search(String value) async {
    final request = ++_request;
    query = value.trim();
    items = [];
    error = null;
    _page = 0;
    loading = true;
    loadingMore = false;
    hasMore = false;
    notifyListeners();
    try {
      final result = await repository.search(query: query);
      if (_disposed || request != _request) return;
      items = result.items;
      _page = result.page;
      hasMore = result.hasMore;
    } on ApiError catch (failure) {
      if (!_disposed && request == _request) error = failure;
    } finally {
      if (!_disposed && request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> nextPage() async {
    if (loading || loadingMore || !hasMore) return;
    final request = _request;
    loadingMore = true;
    error = null;
    notifyListeners();
    try {
      final result = await repository.search(query: query, page: _page + 1);
      if (_disposed || request != _request) return;
      final ids = items.map((e) => e.id).toSet();
      items = [...items, ...result.items.where((e) => ids.add(e.id))];
      _page = result.page;
      hasMore = result.hasMore;
    } on ApiError catch (failure) {
      if (!_disposed && request == _request) error = failure;
    } finally {
      if (!_disposed && request == _request) {
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    repository.removeListener(_refresh);
    _disposed = true;
    _request++;
    super.dispose();
  }
}
