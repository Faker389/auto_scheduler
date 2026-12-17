import 'package:calendar/auth/auth_service.dart';
import 'package:calendar/auth/loginPage.dart';
import 'package:calendar/firebase_options.dart';
import 'package:calendar/screens/help_screen.dart';
import 'package:calendar/screens/home_screen.dart';
import 'package:calendar/theme/app_theme.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/screens/payment_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await HiveService.initHive();
  AppTheme.restore();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder:
          (context, mode, _) => MaterialApp(
            title: 'Auto Scheduler',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: const AuthWrapper(),
            routes: {
              '/home': (context) => const HomeScreen(),
              '/login': (context) => const LoginScreen(),
              '/account': (context) => const HomeScreen(initialPage: 3),
              '/biling': (context) => const PaymentPage(),
              '/billing': (context) => const PaymentPage(),
              '/scheduler': (context) => const HomeScreen(initialPage: 1),
              '/friends': (context) => const HomeScreen(initialPage: 4),
              '/notifications': (context) => const HomeScreen(initialPage: 2),
              '/help': (context) => const HelpScreen(),
            },
          ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: AuthService().authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user != null) {
          return AuthenticatedHome(user: user);
        }

        return const LoginScreen();
      },
    );
  }
}

class AuthenticatedHome extends StatefulWidget {
  final User user;

  const AuthenticatedHome({Key? key, required this.user}) : super(key: key);

  @override
  State<AuthenticatedHome> createState() => _AuthenticatedHomeState();
}

class _AuthenticatedHomeState extends State<AuthenticatedHome> {
  late Future<void> _cacheUserFuture;

  @override
  void initState() {
    super.initState();
    _cacheUserFuture = AuthService().cacheUserData(widget.user);
  }

  @override
  void didUpdateWidget(AuthenticatedHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _cacheUserFuture = AuthService().cacheUserData(widget.user);
    }
  }

  void _retryCacheUser() {
    setState(() {
      _cacheUserFuture = AuthService().cacheUserData(widget.user);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Existing installations may already have a valid local profile cache.
    if (HiveService().getUserUuid() == widget.user.uid) {
      return const HomeScreen();
    }

    return FutureBuilder(
      future: _cacheUserFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Unable to load your profile. Check your connection and try again.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _retryCacheUser,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return const HomeScreen();
      },
    );
  }
}
