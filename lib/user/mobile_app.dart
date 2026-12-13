import 'package:flutter/material.dart';
import 'package:responsive_framework/responsive_framework.dart';
import 'package:ucstt_voting/user/download_prompt.dart';
import 'package:ucstt_voting/user/loading.dart';
import 'package:ucstt_voting/user/welcome_screen/onboard.dart';

/// Root widget for the mobile app (APK + iOS).
/// Hosts User and Judge flows.
class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  /// Shared theme mode controller so screens (e.g. BottomNav) can toggle
  /// light/dark mode without nesting a second MaterialApp.
  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  // ── Brand colour tokens ────────────────────────────────────────────────────
  static const Color _navyDeep   = Color(0xFF0f3460);
  static const Color _navyMid    = Color(0xFF16213e);
  static const Color _goldLight  = Color(0xFFFFCA28);
  static const Color _goldDark   = Color(0xFFF9A825);

  // ── Light theme ────────────────────────────────────────────────────────────
  static ThemeData get _lightTheme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _navyDeep,
      primary:   _navyDeep,
      secondary: _goldLight,
      surface:   const Color(0xFFF5F7FA),
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: const Color(0xFFF5F7FA),
    fontFamily: 'Roboto',

    // AppBar
    appBarTheme: const AppBarTheme(
      backgroundColor: _navyDeep,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
      iconTheme: IconThemeData(color: Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
    ),

    // Bottom nav (CurvedNavigationBar styled via widget, but default here)
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: _navyDeep,
      selectedItemColor: _goldLight,
      unselectedItemColor: Colors.white60,
    ),

    // Cards
    cardTheme: CardThemeData(
      elevation: 4,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Colors.white,
    ),

    // Elevated button
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _navyDeep,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),

    // OutlinedButton
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _navyDeep,
        side: const BorderSide(color: _navyDeep),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    ),

    // Input decoration
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDDE3EE)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDDE3EE)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _navyDeep, width: 2),
      ),
      labelStyle: const TextStyle(color: Color(0xFF6B7A9F)),
      prefixIconColor: _navyDeep,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),

    // Text
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
          color: _navyMid, fontWeight: FontWeight.bold, fontSize: 24),
      titleLarge: TextStyle(
          color: _navyMid, fontWeight: FontWeight.w600, fontSize: 20),
      bodyMedium: TextStyle(color: Color(0xFF3D4A6B), fontSize: 14),
    ),

    // Divider
    dividerTheme: const DividerThemeData(
      color: Color(0xFFDDE3EE),
      thickness: 1,
    ),

    // Snackbar
    snackBarTheme: SnackBarThemeData(
      backgroundColor: _navyMid,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      behavior: SnackBarBehavior.floating,
    ),
  );

  // ── Dark theme — Ocean Teal + Gold ────────────────────────────────────────
  // Background: deep ocean teal  #0A1628
  // Surface/cards:               #102040
  // Borders:                     #1A3050
  // Accent:                      Gold (#FFD700 / #F9A825)
  static ThemeData get _darkTheme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0A1628),
      primary:   _goldLight,
      secondary: _goldDark,
      surface:   const Color(0xFF0A1628),
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: const Color(0xFF0A1628),
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF0A1628),
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 4,
      color: const Color(0xFF102040),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      shadowColor: Colors.black54,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _goldDark,
        foregroundColor: Colors.black87,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _goldLight,
        side: const BorderSide(color: Color(0xFFFFCA28)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF102040),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF1A3050)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF1A3050)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _goldLight, width: 2),
      ),
      labelStyle: const TextStyle(color: Colors.white54),
      hintStyle: const TextStyle(color: Colors.white30),
      prefixIconColor: _goldLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFF1A3050),
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF102040),
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      behavior: SnackBarBehavior.floating,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, mode, __) => MaterialApp(
        title: 'UCSTT Voting',
        debugShowCheckedModeBanner: false,
        theme:      _lightTheme,
        darkTheme:  _darkTheme,
        themeMode:  mode,
        // ── Responsive breakpoints ─────────────────────────────────────────
        builder: (context, child) => ResponsiveBreakpoints.builder(
          child: child!,
          breakpoints: const [
            Breakpoint(start: 0,    end: 480,  name: MOBILE),
            Breakpoint(start: 481,  end: 800,  name: TABLET),
            Breakpoint(start: 801,  end: 1920, name: DESKTOP),
          ],
        ),
        initialRoute: '/',
        routes: {
          '/':        (_) => const Loading(),
          '/onboard': (_) => const Onboard(),
          '/download': (_) => const DownloadPromptScreen(),
        },
      ),
    );
  }
}
