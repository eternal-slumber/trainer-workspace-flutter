import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/data/auth_repository.dart';

const mediaChannel = MethodChannel('trainer_workspace/media');

String? mediaSession(AuthRepository auth) =>
    auth.user == null || auth.signingOut
    ? null
    : jsonEncode([
        auth.isDemo ? 'demo://trainer_workspace' : auth.baseUrl,
        auth.user!.id,
        auth.navigationEpoch,
      ]);

Future<void> publishMediaSession(AuthRepository auth) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await mediaChannel.invokeMethod<void>('session', mediaSession(auth));
  } on MissingPluginException {
    // Widget tests and platforms without the Android implementation.
  }
}

class MaterialsButton extends StatelessWidget {
  const MaterialsButton({
    super.key,
    required this.auth,
    required this.ownerType,
    required this.ownerId,
  });

  final AuthRepository auth;
  final String ownerType;
  final int ownerId;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.perm_media_outlined),
    label: const Text('Материалы'),
    onPressed: () async {
      if (defaultTargetPlatform != TargetPlatform.android) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Камера и материалы доступны на Android.'),
          ),
        );
        return;
      }
      final session = mediaSession(auth);
      if (session == null) return;
      try {
        await publishMediaSession(auth);
        if (session != mediaSession(auth)) return;
        await mediaChannel.invokeMethod<void>('open', {
          'session': session,
          'server_origin': auth.isDemo
              ? 'demo://trainer_workspace'
              : auth.baseUrl,
          'user_id': auth.user!.id,
          'owner_type': ownerType,
          'owner_id': ownerId,
        });
      } on PlatformException catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.message ?? 'Материалы недоступны.')),
          );
        }
      } on MissingPluginException {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Материалы недоступны в этой сборке.'),
            ),
          );
        }
      }
    },
  );
}
