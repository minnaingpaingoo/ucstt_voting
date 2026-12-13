import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/admin/admin_dashboard.dart';
import 'package:ucstt_voting/admin/admin_login.dart';

/// Root widget for the Flutter Web admin panel.
/// Uses FirebaseAuth stream + Admin collection role check to guard the
/// dashboard route — direct URL access to /dashboard without a verified admin
/// session redirects to /login.
class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UCSTT Voting — Admin',
      debugShowCheckedModeBanner: false,
      theme: _buildAdminTheme(),
      // Auth + role-aware home: shows dashboard only if logged in AND in Admin whitelist.
      home: const _AdminRoleGate(
        authenticatedBuilder: _buildDashboard,
        unauthenticatedBuilder: _buildLogin,
      ),
      // Named routes still work for pushReplacementNamed('/login') etc.
      routes: {
        '/login': (_) => const AdminLogin(),
        '/dashboard': (_) => const _AuthGuard(child: AdminDashboard()),
      },
    );
  }

  static Widget _buildDashboard() => const AdminDashboard();
  static Widget _buildLogin() => const AdminLogin();

  ThemeData _buildAdminTheme() {
    final base = ThemeData.dark();
    final textTheme = GoogleFonts.interTextTheme(base.textTheme);

    return base.copyWith(
      scaffoldBackgroundColor: const Color(0xFF0D0D1A),
      colorScheme: base.colorScheme.copyWith(
        primary: const Color(0xFFF59E0B),
        secondary: const Color(0xFFF59E0B),
        surface: const Color(0xFF12122A),
        onSurface: Colors.white,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF12122A),
        elevation: 0,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF1A1A35),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1A1A35),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 1.5),
        ),
        labelStyle: const TextStyle(color: Colors.white60),
        hintStyle: const TextStyle(color: Colors.white38),
        prefixIconColor: Colors.white60,
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: 0.08),
        thickness: 1,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF59E0B),
          foregroundColor: Colors.black,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding:
              const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Verifies whether [user] is present in the Firestore `Admin` whitelist.
/// Checks UID doc, lowercase email doc, and `Email` field for compatibility.
Future<bool> _isVerifiedAdmin(User user) async {
  try {
    final byUid = await FirebaseFirestore.instance
        .collection('Admin')
        .doc(user.uid)
        .get();
    if (byUid.exists) return true;

    final email = user.email?.trim().toLowerCase();
    if (email == null || email.isEmpty) return false;

    final byId = await FirebaseFirestore.instance
        .collection('Admin')
        .doc(email)
        .get();
    if (byId.exists) return true;

    final byField = await FirebaseFirestore.instance
        .collection('Admin')
        .where('Email', isEqualTo: email)
        .limit(1)
        .get();
    return byField.docs.isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// Auth + Admin-role gate used as the root of [AdminApp].
/// Caches the role check future per UID so window resizes / rebuilds never
/// unmount and remount [AdminDashboard].
class _AdminRoleGate extends StatefulWidget {
  final Widget Function() authenticatedBuilder;
  final Widget Function() unauthenticatedBuilder;

  const _AdminRoleGate({
    required this.authenticatedBuilder,
    required this.unauthenticatedBuilder,
  });

  @override
  State<_AdminRoleGate> createState() => _AdminRoleGateState();
}

class _AdminRoleGateState extends State<_AdminRoleGate> {
  String? _checkedUid;
  Future<bool>? _roleFuture;

  Future<bool> _futureFor(User user) {
    if (_checkedUid != user.uid || _roleFuture == null) {
      _checkedUid = user.uid;
      _roleFuture = _isVerifiedAdmin(user);
    }
    return _roleFuture!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AdminLoadingScaffold();
        }
        final user = snapshot.data;
        if (user == null) {
          _checkedUid = null;
          _roleFuture = null;
          return widget.unauthenticatedBuilder();
        }

        return FutureBuilder<bool>(
          future: _futureFor(user),
          builder: (context, roleSnap) {
            if (roleSnap.connectionState == ConnectionState.waiting) {
              return const _AdminLoadingScaffold();
            }
            if (roleSnap.data == true) {
              return widget.authenticatedBuilder();
            }
            // Signed-in user is NOT an admin — sign out and show login.
            FirebaseAuth.instance.signOut();
            return widget.unauthenticatedBuilder();
          },
        );
      },
    );
  }
}

/// Route guard used for named routes: redirects to /login if not an admin.
class _AuthGuard extends StatelessWidget {
  final Widget child;
  const _AuthGuard({required this.child});

  @override
  Widget build(BuildContext context) {
    return _AdminRoleGate(
      authenticatedBuilder: () => child,
      unauthenticatedBuilder: () {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            Navigator.pushReplacementNamed(context, '/login');
          }
        });
        return const Scaffold(backgroundColor: Color(0xFF0D0D1A));
      },
    );
  }
}

class _AdminLoadingScaffold extends StatelessWidget {
  const _AdminLoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0D0D1A),
      body: Center(
        child: CircularProgressIndicator(color: Color(0xFFF59E0B)),
      ),
    );
  }
}
