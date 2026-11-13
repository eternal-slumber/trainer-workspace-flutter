import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/features/local/data/local_store.dart';
import 'package:tr_workspace/features/media/presentation/materials_button.dart';

class TestLocalStore {
  final rows = <String, Map<String, dynamic>>{};
  final writes = <Map<String, dynamic>>[];
  String key(Map data) =>
      '${data['server_key']}|${data['user_id']}|${data['training_plan_id']}';
  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mediaChannel, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(localChannel, (call) async {
          final data = Map<String, dynamic>.from(call.arguments as Map);
          switch (call.method) {
            case 'draft.save':
              final row = {
                ...data,
                'local_id': rows[key(data)]?['local_id'] ?? rows.length + 1,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              };
              rows[key(data)] = row;
              writes.add(Map.of(row));
              return row;
            case 'draft.get':
              return rows[key(data)];
            case 'draft.list':
              return rows.values
                  .where(
                    (row) =>
                        row['server_key'] == data['server_key'] &&
                        row['user_id'] == data['user_id'],
                  )
                  .toList();
            case 'draft.delete':
              rows.remove(key(data));
              return null;
            case 'open':
              return null;
          }
          throw PlatformException(code: 'unknown');
        });
  }

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(localChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mediaChannel, null);
  }
}
