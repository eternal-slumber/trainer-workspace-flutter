import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/theme/app_theme.dart';
import '../features/auth/presentation/welcome_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/media/presentation/materials_button.dart';
import 'auth_scope.dart';

class TrainerWorkspaceApp extends StatefulWidget {
  const TrainerWorkspaceApp({super.key, this.authRepository});

  final AuthRepository? authRepository;

  @override
  State<TrainerWorkspaceApp> createState() => _TrainerWorkspaceAppState();
}

class _TrainerWorkspaceAppState extends State<TrainerWorkspaceApp> {
  late final _auth = widget.authRepository ?? AuthRepository();

  @override
  void initState() {
    super.initState();
    _auth.addListener(_publishMediaSession);
    _publishMediaSession();
  }

  void _publishMediaSession() => publishMediaSession(_auth);

  @override
  void dispose() {
    _auth.removeListener(_publishMediaSession);
    if (widget.authRepository == null) _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScope(
      repository: _auth,
      child: ListenableBuilder(
        listenable: _auth,
        builder: (context, _) => MaterialApp(
          key: ValueKey(_auth.navigationEpoch),
          title: 'Trainer Workspace',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          darkTheme: buildAppTheme(brightness: Brightness.dark),
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: _auth.user != null
              ? const HomeScreen()
              : _auth.showLogin && !_auth.isDemo
              ? const LoginScreen()
              : const WelcomeScreen(),
        ),
      ),
    );
  }
}
