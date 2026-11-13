import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../data/local_store.dart';

Future<void> openLocalTool(
  BuildContext context,
  AuthRepository auth,
  String screen, [
  Map<String, dynamic> data = const {},
]) async {
  try {
    await LocalStore(auth).call('open', {'screen': screen, ...data});
  } on ApiError catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}
