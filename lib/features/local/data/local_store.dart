import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../media/presentation/materials_button.dart';

const localChannel = MethodChannel('trainer_workspace/local');

class LocalStore {
  LocalStore(this.auth)
    : session = mediaSession(auth),
      userId = auth.user?.id,
      server = auth.isDemo ? 'demo://trainer_workspace' : auth.baseUrl;
  final AuthRepository auth;
  final String? session;
  final int? userId;
  final String server;
  bool get available => defaultTargetPlatform == TargetPlatform.android;

  Future<dynamic> call(
    String method, [
    Map<String, dynamic> data = const {},
  ]) async {
    if (!available) {
      throw const ApiError('Локальное хранилище доступно на Android.');
    }
    if (session == null || session != mediaSession(auth)) {
      throw const ApiError('Сеанс изменился. Войдите снова.', statusCode: 401);
    }
    try {
      await publishMediaSession(auth);
      return await localChannel.invokeMethod<dynamic>(method, {
        ...data,
        'session': session,
        'server_key': server,
        'user_id': userId,
      });
    } on PlatformException catch (error) {
      throw ApiError(error.message ?? 'Ошибка локального хранилища.');
    } on MissingPluginException {
      throw const ApiError('Локальное хранилище недоступно в этой сборке.');
    }
  }
}
