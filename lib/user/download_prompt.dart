import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/sync_service.dart';
import 'package:ucstt_voting/user/bottom_nav/bottomnav.dart';

/// Shown after the splash (and optionally after onboarding) to let the user
/// choose whether to sync the latest Firestore data before entering the app.
///
/// Flow:
///   "Download & Continue" → SyncService.syncData() → BottomNav
///   "Skip for now"        → BottomNav (uses previously cached data)
class DownloadPromptScreen extends StatefulWidget {
  const DownloadPromptScreen({super.key});

  @override
  State<DownloadPromptScreen> createState() => _DownloadPromptScreenState();
}

class _DownloadPromptScreenState extends State<DownloadPromptScreen>
    with SingleTickerProviderStateMixin {
  bool _isDownloading = false;
  String _statusMessage = '';
  double _progress = 0;

  late AnimationController _entryController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _entryController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entryController, curve: Curves.easeOut));
    _entryController.forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  // ── Internet check ─────────────────────────────────────────────────────────

  /// Returns true if the device has a real internet connection.
  /// First checks the network interface via connectivity_plus,
  /// then confirms with a socket ping to avoid false positives on
  /// captive portals / Wi-Fi with no upstream.
  Future<bool> _checkInternet() async {
    try {
      // Step 1: check if any network interface is active
      final result = await Connectivity().checkConnectivity();
      if (result.contains(ConnectivityResult.none)) return false;

      // Step 2: confirm real internet access with a socket connection
      final socket = await Socket.connect('8.8.8.8', 53,
          timeout: const Duration(seconds: 5));
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── No-internet dialog ─────────────────────────────────────────────────────

  void _showNoInternetDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: const Color(0xFF102040),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withValues(alpha: 0.12),
                  border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.5), width: 1.5),
                ),
                child: const Icon(Icons.wifi_off_rounded,
                    size: 34, color: Colors.redAccent),
              ),
              const SizedBox(height: 20),
              // Title
              const Text(
                'No Internet Connection',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              // Body
              Text(
                'Please connect to the internet and try again.\n\nYou can still tap "Skip for now" to use previously downloaded data.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 13.5,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              // Retry button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black87,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _downloadAndContinue(); // retry
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ),
              const SizedBox(height: 10),
              // Dismiss
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Dismiss',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _downloadAndContinue() async {
    // ── 1. Check connectivity before starting ──────────────────────────────
    setState(() {
      _isDownloading = true;
      _statusMessage = 'Checking connection…';
      _progress = 0.05;
    });

    final hasInternet = await _checkInternet();
    if (!mounted) return;

    if (!hasInternet) {
      setState(() {
        _isDownloading = false;
        _statusMessage = '';
      });
      _showNoInternetDialog();
      return;
    }

    // ── 2. Proceed with download ───────────────────────────────────────────
    setState(() {
      _statusMessage = 'Connecting to server…';
      _progress = 0.1;
    });

    try {
      // Simulate progress steps for better UX
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      setState(() { _statusMessage = 'Fetching categories…'; _progress = 0.3; });

      await SyncService().syncData();

      if (!mounted) return;
      setState(() { _statusMessage = 'Saving data…'; _progress = 0.9; });

      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      setState(() { _statusMessage = 'Done!'; _progress = 1.0; });

      await Future.delayed(const Duration(milliseconds: 350));
      _goToHome();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _statusMessage = 'Download failed. Using cached data.';
      });
      await Future.delayed(const Duration(seconds: 2));
      _goToHome();
    }
  }

  void _skipAndContinue() => _goToHome();

  void _goToHome() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const BottomNav(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF1a1a2e),
              Color(0xFF16213e),
              Color(0xFF0f3460),
            ],
          ),
        ),
        child: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    const Spacer(flex: 2),

                    // ── Logo ────────────────────────────────────────────────
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.07),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.55),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.amber.withValues(alpha: 0.12),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/logo.png',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.how_to_vote,
                            size: 56,
                            color: Colors.amber,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 36),

                    // ── Title ────────────────────────────────────────────────
                    const Text(
                      'Sync Latest Data',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 14),

                    // ── Description ──────────────────────────────────────────
                    Text(
                      'Download the latest nominees, categories and voting data from the server for the best experience.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.70),
                        fontSize: 15,
                        height: 1.55,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 48),

                    // ── Download progress area ───────────────────────────────
                    if (_isDownloading) ...[
                      // Progress bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 6,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.amber),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _statusMessage,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 13,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ] else if (_statusMessage.isNotEmpty) ...[
                      // Error / fallback message
                      Text(
                        _statusMessage,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 13,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                    ],

                    const Spacer(),

                    // ── Primary button: Download & Continue ──────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: _isDownloading
                              ? null
                              : const LinearGradient(
                                  colors: [
                                    Color(0xFFFFCA28),
                                    Color(0xFFF9A825),
                                  ],
                                ),
                          color: _isDownloading ? Colors.white10 : null,
                          boxShadow: _isDownloading
                              ? []
                              : [
                                  BoxShadow(
                                    color: Colors.amber.withValues(alpha: 0.35),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _isDownloading ? null : _downloadAndContinue,
                            child: Center(
                              child: _isDownloading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.amber,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.download_rounded,
                                            color: Colors.black87, size: 20),
                                        SizedBox(width: 8),
                                        Text(
                                          'Download & Continue',
                                          style: TextStyle(
                                            color: Colors.black87,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ── Secondary button: Skip ───────────────────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: TextButton(
                        onPressed: _isDownloading ? null : _skipAndContinue,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white54,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.skip_next_rounded, size: 18),
                            SizedBox(width: 6),
                            Text(
                              'Skip for now',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
