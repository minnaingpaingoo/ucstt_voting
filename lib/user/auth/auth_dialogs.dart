import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:ucstt_voting/admin/admin_dashboard.dart';
import 'package:ucstt_voting/judge/judge_dashboard.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/google_auth_service.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/services/sync_service.dart';
import 'package:ucstt_voting/user/bottom_nav/bottomnav.dart';

/// Encapsulates Login, Registration, Password Reset, Google Sign-In routing,
/// and Logout flows previously embedded inside [BottomNav].
class UserAuthDialogs {
  const UserAuthDialogs._();

  static Future<bool> _hasInternet() async {
    final result = await Connectivity().checkConnectivity();
    return result.any((r) => r != ConnectivityResult.none);
  }

  static String _authErrorMessage(String code, String? fallback) {
    switch (code) {
      case 'user-not-found':
      case 'invalid-credential':
        return 'Invalid email or password.';
      case 'wrong-password':
        return 'Incorrect password.';
      case 'invalid-email':
        return 'The email address is not valid.';
      case 'weak-password':
        return 'Password is too weak (min 6 characters).';
      case 'email-already-in-use':
        return 'An account already exists for this email.';
      default:
        return fallback ?? 'An unexpected error occurred.';
    }
  }

  static void _showSnack(
    BuildContext context,
    String message, {
    bool isError = true,
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: backgroundColor,
        duration: duration,
        content: Text(
          message,
          style: TextStyle(
            fontSize: 15,
            color: backgroundColor != null
                ? Colors.black87
                : (isError ? Colors.redAccent : Colors.green),
          ),
        ),
      ),
    );
  }

  static Future<void> _saveUserData(Map<String, dynamic> userData) async {
    final helper = SharedPreferenceHelper();
    await helper.saveUserId((userData['Id'] as String?) ?? '');
    await helper.saveUserName((userData['Name'] as String?) ?? '');
    await helper.saveUserEmail((userData['Email'] as String?) ?? '');
    await helper.saveUserClassName((userData['Class'] as String?) ?? '');
  }

  static Future<bool> _isAdmin(String normalizedEmail) async {
    final byId = await FirebaseFirestore.instance
        .collection('Admin')
        .doc(normalizedEmail)
        .get();
    if (byId.exists) return true;
    final byField = await FirebaseFirestore.instance
        .collection('Admin')
        .where('Email', isEqualTo: normalizedEmail)
        .limit(1)
        .get();
    return byField.docs.isNotEmpty;
  }

  static Future<bool> _isJudge(String uid, String normalizedEmail) async {
    final byId =
        await FirebaseFirestore.instance.collection('Judges').doc(uid).get();
    if (byId.exists) return true;
    final byEmail = await FirebaseFirestore.instance
        .collection('Judges')
        .where('email', isEqualTo: normalizedEmail)
        .limit(1)
        .get();
    return byEmail.docs.isNotEmpty;
  }

  static Future<void> _navigateToUserHome(BuildContext context) async {
    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Text('Downloading Data...'),
          ],
        ),
      ),
    );

    await SyncService().syncData();

    if (!context.mounted) return;
    Navigator.of(context).pop(); // close loading dialog
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const BottomNav()),
    );
  }

  static Future<void> _routeAuthenticatedUser({
    required BuildContext context,
    required User user,
    required bool requireEmailVerification,
    void Function(String, {bool isError})? onMessage,
    VoidCallback? onEmailNotVerified,
    String missingAccountMessage = 'Account not found. Please register first.',
    bool signOutOnMissing = false,
  }) async {
    final uid = user.uid;
    final normalizedEmail = (user.email ?? '').trim().toLowerCase();

    if (await _isAdmin(normalizedEmail)) {
      if (!context.mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const AdminDashboard()),
      );
      return;
    }

    if (await _isJudge(uid, normalizedEmail)) {
      if (!context.mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const JudgeDashboard()),
      );
      return;
    }

    final userDoc =
        await FirebaseFirestore.instance.collection('Users').doc(uid).get();

    if (userDoc.exists) {
      if (requireEmailVerification && !user.emailVerified) {
        try {
          await user.sendEmailVerification();
        } catch (_) {}
        await FirebaseAuth.instance.signOut();
        const msg =
            'Email not verified. A new verification link has been sent '
            'to your inbox. Please verify before logging in.';
        if (onMessage != null) {
          onMessage(msg, isError: true);
        } else {
          _showSnack(context, msg);
        }
        onEmailNotVerified?.call();
        return;
      }

      final userData = userDoc.data() as Map<String, dynamic>;
      await _saveUserData(userData);
      if (!context.mounted) return;
      await _navigateToUserHome(context);
      return;
    }

    if (signOutOnMissing) {
      await GoogleAuthService.signOut();
    }
    if (onMessage != null) {
      onMessage(missingAccountMessage, isError: true);
    } else {
      _showSnack(context, missingAccountMessage);
    }
  }

  // ── Shared UI helpers ───────────────────────────────────────────────────────

  static InputDecoration _inputDec(
    ColorScheme cs,
    String label,
    String hint,
    IconData icon, {
    Widget? suffix,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: cs.primary),
        suffixIcon: suffix,
        filled: true,
        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.outline.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.error, width: 2),
        ),
      );

  static Widget _dialogBanner({
    required ColorScheme cs,
    required String? msg,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    if (msg == null) return const SizedBox.shrink();
    final bg = isError ? cs.errorContainer : cs.primaryContainer;
    final fg = isError ? cs.onErrorContainer : cs.onPrimaryContainer;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: fg,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(msg, style: TextStyle(color: fg, fontSize: 13))),
          GestureDetector(
            onTap: onDismiss,
            child: Icon(Icons.close_rounded, size: 16, color: fg),
          ),
        ],
      ),
    );
  }

  // ── Login Dialog ────────────────────────────────────────────────────────────

  static void showLoginDialog(
    BuildContext context, {
    VoidCallback? onAuthChanged,
  }) {
    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        bool obscure = true;
        String? dialogMsg;
        bool dialogMsgIsError = true;
        bool showResend = false;

        return StatefulBuilder(builder: (ctx, setLocalState) {
          void notify(String msg, {bool isError = true}) {
            if (!ctx.mounted) return;
            setLocalState(() {
              dialogMsg = msg;
              dialogMsgIsError = isError;
            });
            Future.delayed(const Duration(seconds: 4), () {
              if (ctx.mounted) setLocalState(() => dialogMsg = null);
            });
          }

          return Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.primary.withValues(alpha: 0.12),
                        ),
                        child: Icon(Icons.lock_rounded,
                            size: 30, color: cs.primary),
                      ),
                      const SizedBox(height: 14),
                      Text('Welcome Back',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface)),
                      const SizedBox(height: 4),
                      Text('Sign in to your account',
                          style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface.withValues(alpha: 0.55))),
                      const SizedBox(height: 24),
                      _dialogBanner(
                        cs: cs,
                        msg: dialogMsg,
                        isError: dialogMsgIsError,
                        onDismiss: () => setLocalState(() => dialogMsg = null),
                      ),
                      if (showResend) ...[
                        TextButton.icon(
                          onPressed: () async {
                            setLocalState(() => showResend = false);
                            try {
                              if (!await _hasInternet()) {
                                notify('No internet connection.',
                                    isError: true);
                                return;
                              }
                              final cred = await FirebaseAuth.instance
                                  .signInWithEmailAndPassword(
                                email: emailController.text.trim(),
                                password: passwordController.text.trim(),
                              );
                              await cred.user!.sendEmailVerification();
                              await FirebaseAuth.instance.signOut();
                              notify(
                                'Verification email resent! Check your '
                                'inbox and spam folder.',
                                isError: false,
                              );
                            } catch (_) {
                              notify(
                                'Could not resend. Please try again later.',
                                isError: true,
                              );
                            }
                          },
                          icon: const Icon(Icons.mark_email_unread_outlined,
                              size: 16),
                          label: const Text('Resend Verification Email'),
                        ),
                        const SizedBox(height: 4),
                      ],
                      TextFormField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Please enter email'
                            : null,
                        decoration: _inputDec(cs, 'Email', 'Enter your email',
                            Icons.email_outlined),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: passwordController,
                        obscureText: obscure,
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Please enter password'
                            : null,
                        decoration: _inputDec(
                          cs,
                          'Password',
                          'Enter your password',
                          Icons.lock_outlined,
                          suffix: IconButton(
                            icon: Icon(
                              obscure ? Icons.visibility_off : Icons.visibility,
                              color: cs.onSurface.withValues(alpha: 0.5),
                            ),
                            onPressed: () =>
                                setLocalState(() => obscure = !obscure),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              showRegisterDialog(context,
                                  onAuthChanged: onAuthChanged);
                            },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text('Register',
                                style: TextStyle(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600)),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              showPasswordResetDialog(context,
                                  onAuthChanged: onAuthChanged);
                            },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text('Forgot password?',
                                style: TextStyle(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () async {
                            if (!formKey.currentState!.validate()) return;
                            if (!await _hasInternet()) {
                              notify(
                                'No internet connection. Please check your network.',
                                isError: true,
                              );
                              return;
                            }
                            try {
                              final cred = await FirebaseAuth.instance
                                  .signInWithEmailAndPassword(
                                email: emailController.text.trim(),
                                password: passwordController.text.trim(),
                              );
                              if (ctx.mounted && cred.user != null) {
                                await _routeAuthenticatedUser(
                                  context: context,
                                  user: cred.user!,
                                  requireEmailVerification: true,
                                  onMessage: notify,
                                  onEmailNotVerified: () =>
                                      setLocalState(() => showResend = true),
                                );
                              }
                            } on FirebaseAuthException catch (e) {
                              notify(_authErrorMessage(e.code, e.message),
                                  isError: true);
                            }
                            onAuthChanged?.call();
                          },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Login',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                            child: Divider(
                                color: cs.outline.withValues(alpha: 0.3))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('or',
                              style: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.45),
                                  fontSize: 12)),
                        ),
                        Expanded(
                            child: Divider(
                                color: cs.outline.withValues(alpha: 0.3))),
                      ]),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              if (!await _hasInternet()) {
                                notify(
                                  'No internet connection. Please check your network.',
                                  isError: true,
                                );
                                return;
                              }
                              final credential =
                                  await GoogleAuthService.signInWithGoogle();
                              if (credential == null) return;
                              if (ctx.mounted) Navigator.pop(ctx);
                              final user = FirebaseAuth.instance.currentUser;
                              if (user != null && context.mounted) {
                                await _routeAuthenticatedUser(
                                  context: context,
                                  user: user,
                                  requireEmailVerification: false,
                                  missingAccountMessage:
                                      'No user account found for this Google account. '
                                      'Please register with email/password first.',
                                  signOutOnMissing: true,
                                );
                              }
                            } catch (_) {
                              notify('Google Sign-In failed. Please try again.',
                                  isError: true);
                            }
                          },
                          icon: const Icon(Icons.g_mobiledata,
                              size: 26, color: Colors.red),
                          label: const Text('Continue with Google',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: BorderSide(
                                color: cs.outline.withValues(alpha: 0.5)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('Cancel',
                            style: TextStyle(
                                color: cs.onSurface.withValues(alpha: 0.5))),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
  }

  // ── Register Dialog ─────────────────────────────────────────────────────────

  static void showRegisterDialog(
    BuildContext context, {
    VoidCallback? onAuthChanged,
  }) {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        bool obscure = true;
        String? selectedClass;
        List<Map<String, dynamic>> classList = [];
        bool loadedClasses = false;
        String? dialogMsg;
        bool dialogMsgIsError = true;

        return StatefulBuilder(builder: (ctx, setLocalState) {
          if (!loadedClasses) {
            loadedClasses = true;
            DatabaseMethods().getLocalClasses().then((list) {
              if (ctx.mounted && list.isNotEmpty) {
                setLocalState(() => classList = list);
              }
            });
          }

          void notify(String msg, {bool isError = true}) {
            if (!ctx.mounted) return;
            setLocalState(() {
              dialogMsg = msg;
              dialogMsgIsError = isError;
            });
            Future.delayed(const Duration(seconds: 4), () {
              if (ctx.mounted) setLocalState(() => dialogMsg = null);
            });
          }

          return Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.primary.withValues(alpha: 0.12),
                        ),
                        child: Icon(Icons.person_add_rounded,
                            size: 30, color: cs.primary),
                      ),
                      const SizedBox(height: 14),
                      Text('Create Account',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface)),
                      const SizedBox(height: 4),
                      Text('Fill in your details below',
                          style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface.withValues(alpha: 0.55))),
                      const SizedBox(height: 24),
                      _dialogBanner(
                        cs: cs,
                        msg: dialogMsg,
                        isError: dialogMsgIsError,
                        onDismiss: () => setLocalState(() => dialogMsg = null),
                      ),
                      TextFormField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter name'
                            : null,
                        decoration: _inputDec(cs, 'Full Name',
                            'Enter your name', Icons.person_outlined),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter email'
                            : null,
                        decoration: _inputDec(cs, 'Email', 'Enter your email',
                            Icons.email_outlined),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: passwordController,
                        obscureText: obscure,
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Please enter password'
                            : null,
                        decoration: _inputDec(
                          cs,
                          'Password',
                          'Enter your password',
                          Icons.lock_outlined,
                          suffix: IconButton(
                            icon: Icon(
                              obscure ? Icons.visibility_off : Icons.visibility,
                              color: cs.onSurface.withValues(alpha: 0.5),
                            ),
                            onPressed: () =>
                                setLocalState(() => obscure = !obscure),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      classList.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline,
                                      size: 16,
                                      color:
                                          cs.onSurface.withValues(alpha: 0.45)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Sync data first to see classes',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurface
                                            .withValues(alpha: 0.45)),
                                  ),
                                ],
                              ),
                            )
                          : DropdownButtonFormField<String>(
                              initialValue: selectedClass,
                              validator: (v) => (v == null || v.isEmpty)
                                  ? 'Please select a class'
                                  : null,
                              onChanged: (v) =>
                                  setLocalState(() => selectedClass = v),
                              decoration: _inputDec(
                                cs,
                                'Class',
                                '',
                                Icons.school_outlined,
                              ),
                              items: classList.map((cls) {
                                final clsName = cls['Name'] as String? ?? '';
                                final code = cls['Code'] as String? ?? '';
                                return DropdownMenuItem<String>(
                                  value: clsName,
                                  child: Text(
                                    code.isNotEmpty
                                        ? '$code - $clsName'
                                        : clsName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              dropdownColor: cs.surface,
                              borderRadius: BorderRadius.circular(12),
                              isExpanded: true,
                            ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          showLoginDialog(context,
                              onAuthChanged: onAuthChanged);
                        },
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: Text('Already have an account? Login',
                            style: TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () async {
                            if (!formKey.currentState!.validate()) return;
                            if (!await _hasInternet()) {
                              notify(
                                'No internet connection. Please check your network.',
                                isError: true,
                              );
                              return;
                            }
                            final regEmail = emailController.text.trim();
                            final regName = nameController.text.trim();
                            final regPass = passwordController.text;
                            final regClass = selectedClass ?? '';
                            try {
                              final cred = await FirebaseAuth.instance
                                  .createUserWithEmailAndPassword(
                                email: regEmail,
                                password: regPass,
                              );
                              final userId = cred.user!.uid;
                              bool emailSent = false;
                              try {
                                await cred.user!.sendEmailVerification();
                                emailSent = true;
                              } catch (_) {}

                              await DatabaseMethods().addUserDetail({
                                'Name': regName,
                                'Email': regEmail,
                                'Class': regClass,
                                'Id': userId,
                                'Voted': 0,
                              }, userId);

                              await FirebaseAuth.instance.signOut();
                              if (ctx.mounted) Navigator.pop(ctx);
                              onAuthChanged?.call();

                              if (context.mounted) {
                                final snackMsg = emailSent
                                    ? '✉️  Verification link sent to $regEmail.\n'
                                        'Check your inbox and spam folder, then log in.'
                                    : 'Account created! Could not send verification email. '
                                        'Try logging in to request a new link.';
                                _showSnack(
                                  context,
                                  snackMsg,
                                  isError: !emailSent,
                                  backgroundColor: emailSent
                                      ? Colors.greenAccent
                                      : Colors.orangeAccent,
                                  duration: const Duration(seconds: 8),
                                );
                              }
                            } on FirebaseException catch (e) {
                              notify(_authErrorMessage(e.code, e.message),
                                  isError: true);
                            }
                          },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Create Account',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('Cancel',
                            style: TextStyle(
                                color: cs.onSurface.withValues(alpha: 0.5))),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
  }

  // ── Password Reset Dialog ───────────────────────────────────────────────────

  static void showPasswordResetDialog(
    BuildContext context, {
    VoidCallback? onAuthChanged,
  }) {
    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        String? dialogMsg;
        bool dialogMsgIsError = true;

        return StatefulBuilder(builder: (ctx, setLocalState) {
          void notify(String msg, {bool isError = true}) {
            if (!ctx.mounted) return;
            setLocalState(() {
              dialogMsg = msg;
              dialogMsgIsError = isError;
            });
            Future.delayed(const Duration(seconds: 4), () {
              if (ctx.mounted) setLocalState(() => dialogMsg = null);
            });
          }

          return Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withValues(alpha: 0.12),
                      ),
                      child: Icon(Icons.lock_reset_rounded,
                          size: 30, color: cs.primary),
                    ),
                    const SizedBox(height: 14),
                    Text('Reset Password',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface)),
                    const SizedBox(height: 4),
                    Text(
                      "Enter your email and we'll send a reset link",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurface.withValues(alpha: 0.55)),
                    ),
                    const SizedBox(height: 24),
                    _dialogBanner(
                      cs: cs,
                      msg: dialogMsg,
                      isError: dialogMsgIsError,
                      onDismiss: () => setLocalState(() => dialogMsg = null),
                    ),
                    TextFormField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter email'
                          : null,
                      decoration: _inputDec(cs, 'Email', 'Enter your email',
                          Icons.email_outlined),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showLoginDialog(context, onAuthChanged: onAuthChanged);
                      },
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      child: Text('Back to Login',
                          style: TextStyle(
                              color: cs.primary, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          if (!formKey.currentState!.validate()) return;
                          if (!await _hasInternet()) {
                            notify(
                              'No internet connection. Please check your network.',
                              isError: true,
                            );
                            return;
                          }
                          try {
                            await FirebaseAuth.instance.sendPasswordResetEmail(
                              email: emailController.text.trim(),
                            );
                            notify('Reset link sent! Check your inbox.',
                                isError: false);
                          } catch (e) {
                            final msg = e.toString().contains('user-not-found')
                                ? 'No account found for this email.'
                                : 'An error occurred. Please try again.';
                            notify(msg, isError: true);
                          }
                        },
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: const Text('Send Reset Link',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('Cancel',
                          style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.5))),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }

  // ── Logout Dialog ───────────────────────────────────────────────────────────

  static Future<void> confirmAndLogout(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await SharedPreferenceHelper().clearUserData();
    await SyncService.clearVotedList();
    await SyncService.clearRound2VotedList();
    await GoogleAuthService.signOut();

    if (context.mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const BottomNav()),
      );
    }
  }
}
