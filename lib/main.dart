import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'kolam.dart';
import 'push.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'screens/profile_edit.dart';
import 'theme.dart';

// These two values come from the .env file (see .vscode/launch.json).
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Run with: flutter run --dart-define-from-file=.env'))),
      ),
    );
    return;
  }
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  await initPush();
  runApp(const TeamUpApp());
}

final navigatorKey = GlobalKey<NavigatorState>();

class TeamUpApp extends StatelessWidget {
  const TeamUpApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TeamUp',
    navigatorKey: navigatorKey,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: const Splash(child: AuthGate()),
  );
}

/// Decides what to show: login, profile setup, or the app.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> subscription;
  String? userId;
  bool loading = false;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    userId = supabase.auth.currentUser?.id;
    if (userId != null) load();
    subscription = supabase.auth.onAuthStateChange.listen((_) {
      final id = supabase.auth.currentUser?.id;
      if (id == userId || !mounted) return; // e.g. the login was only refreshed
      userId = id;
      myProfile.value = null;
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
      if (id == null) {
        setState(() {});
      } else {
        load();
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      await loadMyProfile();
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (userId == null) return const LoginScreen();
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (failed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load your profile. Please check your internet.'),
              TextButton(onPressed: load, child: const Text('Try again')),
              TextButton(onPressed: supabase.auth.signOut, child: const Text('Log out')),
            ],
          ),
        ),
      );
    }
    return ValueListenableBuilder(
      valueListenable: myProfile,
      builder: (context, profile, _) => profile == null ? const ProfileEditScreen() : const HomeScreen(),
    );
  }
}
