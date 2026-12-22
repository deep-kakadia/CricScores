import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../home/home_screen.dart';
import '../splash_screen.dart';
import 'login_screen.dart';

/// Decides what the app shows at launch.
///
///   checking   -> splash, while the stored session is restored
///   localOnly  -> straight to the app (this build has no backend configured)
///   signedOut  -> sign-in
///   signedIn   -> the app
///
/// Restoring a session reads from disk, not the network, so a signed-in user
/// with no connection still lands in the app and can keep scoring.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<void> _ready;

  @override
  void initState() {
    super.initState();
    // Kicked off once, not in build(), so a rebuild cannot restart it.
    _ready = context.read<AuthProvider>().initialise();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        final auth = context.watch<AuthProvider>();

        if (snapshot.connectionState != ConnectionState.done ||
            auth.status == AuthStatus.checking) {
          return const SplashScreen(autoAdvance: false);
        }

        if (auth.canUseApp) {
          return const HomeScreen();
        }
        return const LoginScreen();
      },
    );
  }
}
