import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ucstt_voting/admin/admin_app.dart';
import 'package:ucstt_voting/firebase_options.dart';
import 'package:ucstt_voting/user/mobile_app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Pass platform-specific Firebase options (required for Web)
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // ── Mobile-only setup ────────────────────────────────────────────────────
  if (!kIsWeb) {
    // Lock orientation to portrait on Android & iOS
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    // Transparent status bar with dark icons (works on both platforms)
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark, // iOS
      ),
    );
  }

  // kIsWeb  → Admin web panel (Flutter Web / Firebase Hosting)
  // Mobile  → User / Judge app (APK + iOS)
  runApp(kIsWeb ? const AdminApp() : const MobileApp());
}