// lib/main.dart

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Screens
import 'splash_screen.dart';
import 'get_started_screen.dart';
import 'role_selection_screen.dart';
import 'phone_auth_screen.dart';
import 'otp_verification_screen.dart';
import 'driver_home_screen.dart';
// FIX 1: Corrected the import path to reference your local file
import 'driver_profile_page.dart'; // Contains ProfileSetupScreen

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      throw StateError(
        'Missing Supabase config. Pass SUPABASE_URL and SUPABASE_ANON_KEY with --dart-define.',
      );
    }

    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    ).timeout(const Duration(seconds: 10));
    debugPrint('Supabase initialized successfully');
  } catch (e) {
    debugPrint('Supabase initialization error: $e');
  }

  runApp(const TaxigoDriverApp());
}

SupabaseClient get supabase => Supabase.instance.client;

class TaxigoDriverApp extends StatelessWidget {
  const TaxigoDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Taxigo Driver',
      theme: ThemeData(
        primarySwatch: Colors.yellow,
        fontFamily: 'Roboto',
      ),
      //  FIX 1: Set SplashScreen as the initial 'home' widget.
      home: const SplashScreen(),
      routes: {
        // We removed '/: (context) => SplashScreen()', which caused the original error.
        
        //  FIX 2: Add SessionChecker to the routes map so SplashScreen can navigate to it.
        '/session-checker': (context) => const SessionChecker(),

        '/get-started': (context) => GetStartedScreen(),
        '/role-selection': (context) => RoleSelectionScreen(),
        '/phone-auth': (context) => PhoneAuthScreen(),
        '/otp-verification': (context) =>
            OTPVerificationScreen(phoneNumber: ''),
        '/driver-home': (context) => DriverHomeScreen(), 

        '/profile-setup': (context) => ProfileSetupScreen(),
        '/editDailyCommute': (context) => ProfileSetupScreen(),
      },
      debugShowCheckedModeBanner: false,
    );
  }
}

// --- SessionChecker logic remains the same, but it's now called via route ---

class SessionChecker extends StatefulWidget {
  const SessionChecker({super.key});

  @override
  _SessionCheckerState createState() => _SessionCheckerState();
}

class _SessionCheckerState extends State<SessionChecker> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _redirectUser();
    });
  }

  Future<void> _redirectUser() async {
    try {
      debugPrint('SessionChecker: starting redirect flow.');
      await Future.delayed(const Duration(seconds: 1));

      final session = supabase.auth.currentSession;
      final user = session?.user;

      debugPrint('SessionChecker: session = $session, user = $user');

      if (user == null) {
        debugPrint('SessionChecker: no session found, going to get-started.');
        if (mounted) Navigator.pushReplacementNamed(context, '/get-started');
        return;
      }

      final userRole = user.appMetadata['role'];
      final userId = user.id;

      if (userRole != 'driver') {
        debugPrint('SessionChecker: user is not a driver, going to get-started.');
        if (mounted) Navigator.pushReplacementNamed(context, '/get-started');
        return;
      }

      final profileData = await _getInitialRoute(
        userId,
      ).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint(
            'SessionChecker: driver profile fetch timed out, opening driver-home.',
          );
          return {'onboarding_status': 'complete'};
        },
      );

      if (profileData == null || profileData['onboarding_status'] != 'complete') {
        debugPrint(
          'SessionChecker: onboarding incomplete, opening profile-setup.',
        );
        if (mounted) Navigator.pushReplacementNamed(context, '/profile-setup');
        return;
      }

      debugPrint('SessionChecker: opening driver-home.');
      if (mounted) Navigator.pushReplacementNamed(context, '/driver-home');

    } catch (e) {
      print("SESSION CHECK ERROR $e");
      if (mounted) Navigator.pushReplacementNamed(context, '/driver-home');
    }
  }

  Future<Map<String, dynamic>?> _getInitialRoute(String userId) async {
    try {
      final result = await supabase
          .from('drivers')
          .select('onboarding_status, daily_route_id')
          .eq('id', userId)
          .maybeSingle();

      return result;
    } catch (e) {
      print("PROFILE FETCH ERROR $e");
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // This widget only shows a loading indicator while the check runs.
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}

// ------------------------------------------------------------------
//  IMPORTANT: Ensure your splash_screen.dart handles the navigation!
// ------------------------------------------------------------------
// In your lib/splash_screen.dart file, you must add this logic:

/*
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // After 2 seconds, navigate to the SessionChecker
    Future.delayed(const Duration(seconds: 2), () {
      Navigator.pushReplacementNamed(context, '/session-checker');
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.yellow, // Example background
      body: Center(
        // Replace with your actual logo image asset
        child: Text("TaxiGo Splash", style: TextStyle(fontSize: 30, color: Colors.black)),
      ),
    );
  }
}
*/
