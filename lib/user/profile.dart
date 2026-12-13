import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/services/sync_service.dart';
import 'package:ucstt_voting/user/bottom_nav/bottomnav.dart';
import 'package:ucstt_voting/user/terms_and_conditions.dart';
import 'package:ucstt_voting/user/voted_list.dart';
    
class Profile extends StatefulWidget {
  const Profile({super.key});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {

  String? className, name, email, id;
  
  Future<void> getthesharedpref() async {
    final prefs = await Future.wait([
      SharedPreferenceHelper().getUserId(),
      SharedPreferenceHelper().getUserClassName(),
      SharedPreferenceHelper().getUserName(),
      SharedPreferenceHelper().getUserEmail(),
    ]);
    id = prefs[0];
    className = prefs[1];
    name = prefs[2];
    email = prefs[3];

    if (mounted) {
      setState(() {});
    }
  }


  ontheload(){
    getthesharedpref();
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState(){
    ontheload();
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> votedList(BuildContext context) async {
    Navigator.push(context,MaterialPageRoute(builder: (context) => const VotedList()));
  }

  Future<void> deleteAccount(BuildContext context) async {
    // Show confirmation dialog (nullable — tapping outside returns null)
    final bool? confirmDeleteAcc = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogCtx) {
        return AlertDialog(
          title: const Text("Confirm Delete Account"),
          content: const Text("Are you sure you want to delete your account?"),
          actions: [
            TextButton(
              child: const Text("No"),
              onPressed: () {
                Navigator.of(dialogCtx).pop(false);
              },
            ),
            TextButton(
              child: const Text("Yes"),
              onPressed: () {
                Navigator.of(dialogCtx).pop(true);
              },
            ),
          ],
        );
      },
    );

    if (confirmDeleteAcc != true || !mounted) return;

    try {
      final User? user = FirebaseAuth.instance.currentUser;
      final String? targetId = id ?? user?.uid;

      // Delete Auth account first so requires-recent-login is caught before
      // removing the Firestore user document.
      if (user != null) {
        await user.delete();
      }
      if (targetId != null && targetId.isNotEmpty) {
        await DatabaseMethods().deleteUser(targetId);
      }

      // Clear local user session & cached vote lists
      await SharedPreferenceHelper().clearUserData();
      await SyncService.clearVotedList();
      await SyncService.clearRound2VotedList();

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const BottomNav()),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'requires-recent-login'
          ? 'For security, please sign out and sign in again before deleting your account.'
          : (e.message ?? 'Could not delete account.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error deleting account: $e')),
      );
    }
  }

  void editName(String userId, String userName) async {
    String? updatedName = await showEditNameDialog(context, userId, userName);
    if (updatedName != null) {
      setState(() {
        name = updatedName;
      });
    }
  }

  Future<String?> showEditNameDialog(
      BuildContext context, String userId, String currentName) async {
    final nameController = TextEditingController(text: currentName);
    final formKey = GlobalKey<FormState>();

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return StatefulBuilder(builder: (ctx, setSt) {
          return Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 28, vertical: 60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Icon header ──────────────────────────────────────────
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withValues(alpha: 0.12),
                      ),
                      child: Icon(Icons.edit_rounded,
                          size: 26, color: cs.primary),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Edit Name',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Update your display name',
                      style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurface.withValues(alpha: 0.55)),
                    ),
                    const SizedBox(height: 22),

                    // ── Name field ───────────────────────────────────────────
                    TextFormField(
                      controller: nameController,
                      keyboardType: TextInputType.name,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 30,
                      onChanged: (_) => setSt(() {}),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Name cannot be empty';
                        }
                        if (v.trim().length < 2) {
                          return 'Name must be at least 2 characters';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'New Name',
                        hintText: 'Enter your name',
                        counterText: '${nameController.text.length}/30',
                        prefixIcon:
                            Icon(Icons.person_outline, color: cs.primary),
                        filled: true,
                        fillColor:
                            cs.surfaceContainerHighest.withValues(alpha: 0.4),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                                color: cs.outline.withValues(alpha: 0.35))),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                BorderSide(color: cs.primary, width: 2)),
                        errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                BorderSide(color: cs.error, width: 1.5)),
                        focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                BorderSide(color: cs.error, width: 2)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Cancel | Update row ───────────────────────────────────
                    Row(
                      children: [
                        // Cancel
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(
                                  color: cs.outline.withValues(alpha: 0.5)),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('Cancel',
                                style: TextStyle(
                                    color: cs.onSurface.withValues(alpha: 0.6),
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Update
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              if (formKey.currentState!.validate()) {
                                final newName = nameController.text.trim();
                                if (newName == currentName.trim()) {
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  return;
                                }
                                await DatabaseMethods()
                                    .updateUserName(userId, newName);
                                await SharedPreferenceHelper()
                                    .saveUserName(newName);
                                if (ctx.mounted) Navigator.of(ctx).pop(newName);
                              }
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Update',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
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

  Widget infoRow({required IconData icon, required String title, required String value, VoidCallback? onEdit,}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Material(
        borderRadius: BorderRadius.circular(10),
        elevation: 2,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(icon, color: Colors.black),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      value,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit, color: Colors.black),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildActionRow({required IconData icon, required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        child: Material(
          borderRadius: BorderRadius.circular(10),
          elevation: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(icon, color: Colors.black),
                const SizedBox(width: 20),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future <void> termsAndConditions(BuildContext context)async {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const TermsAndConditions()));
  }

  Future<void> changePassword(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final currentCtrl  = TextEditingController();
    final newCtrl      = TextEditingController();
    final confirmCtrl  = TextEditingController();
    final auth = FirebaseAuth.instance;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        bool obscureCurrent = true;
        bool obscureNew     = true;
        bool obscureConfirm = true;
        String? errorMsg;

        InputDecoration fieldDec(String label, String hint, IconData icon,
            {Widget? suffix}) =>
            InputDecoration(
              labelText: label,
              hintText: hint,
              prefixIcon: Icon(icon, color: cs.primary),
              suffixIcon: suffix,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      BorderSide(color: cs.outline.withValues(alpha: 0.35))),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: cs.primary, width: 2)),
              errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: cs.error, width: 1.5)),
              focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: cs.error, width: 2)),
            );

        return StatefulBuilder(builder: (ctx, setSt) {
          return Dialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Icon header ────────────────────────────────────────
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withValues(alpha: 0.12),
                      ),
                      child: Icon(Icons.lock_outline_rounded,
                          size: 26, color: cs.primary),
                    ),
                    const SizedBox(height: 14),
                    Text('Change Password',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface)),
                    const SizedBox(height: 4),
                    Text('Enter your current and new password',
                        style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.55)),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 20),

                    // ── Error banner ───────────────────────────────────────
                    if (errorMsg != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: cs.errorContainer.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(children: [
                          Icon(Icons.error_outline_rounded,
                              color: cs.error, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(errorMsg!,
                                  style: TextStyle(
                                      color: cs.error, fontSize: 13))),
                        ]),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // ── Current Password ───────────────────────────────────
                    TextFormField(
                      controller: currentCtrl,
                      obscureText: obscureCurrent,
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Enter your current password'
                          : null,
                      decoration: fieldDec(
                        'Current Password', 'Enter current password',
                        Icons.lock_outlined,
                        suffix: IconButton(
                          icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: cs.onSurface.withValues(alpha: 0.5)),
                          onPressed: () =>
                              setSt(() => obscureCurrent = !obscureCurrent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── New Password ───────────────────────────────────────
                    TextFormField(
                      controller: newCtrl,
                      obscureText: obscureNew,
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Enter a new password';
                        }
                        if (v.length < 6) {
                          return 'At least 6 characters required';
                        }
                        return null;
                      },
                      decoration: fieldDec(
                        'New Password', 'At least 6 characters',
                        Icons.lock_reset_outlined,
                        suffix: IconButton(
                          icon: Icon(
                              obscureNew
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: cs.onSurface.withValues(alpha: 0.5)),
                          onPressed: () =>
                              setSt(() => obscureNew = !obscureNew),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Confirm New Password ───────────────────────────────
                    TextFormField(
                      controller: confirmCtrl,
                      obscureText: obscureConfirm,
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Please confirm your new password';
                        }
                        if (v != newCtrl.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                      decoration: fieldDec(
                        'Confirm Password', 'Re-enter new password',
                        Icons.lock_outlined,
                        suffix: IconButton(
                          icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: cs.onSurface.withValues(alpha: 0.5)),
                          onPressed: () =>
                              setSt(() => obscureConfirm = !obscureConfirm),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Cancel | Submit row ────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(
                                  color: cs.outline.withValues(alpha: 0.5)),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('Cancel',
                                style: TextStyle(
                                    color:
                                        cs.onSurface.withValues(alpha: 0.6),
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              setSt(() => errorMsg = null);
                              if (!formKey.currentState!.validate()) return;
                              try {
                                final user = auth.currentUser!;
                                final credential =
                                    EmailAuthProvider.credential(
                                  email: user.email!,
                                  password: currentCtrl.text.trim(),
                                );
                                await user.reauthenticateWithCredential(
                                    credential);
                                await user.updatePassword(
                                    newCtrl.text.trim());
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          '✅ Password changed successfully!'),
                                    ),
                                  );
                                }
                              } catch (e) {
                                final code = (e is FirebaseAuthException)
                                    ? e.code
                                    : '';
                                setSt(() {
                                  errorMsg = code == 'wrong-password' ||
                                          code ==
                                              'invalid-credential'
                                      ? 'Current password is incorrect.'
                                      : 'Failed to change password. Try again.';
                                });
                              }
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Submit',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // ── Forgot password link ───────────────────────────────
                    TextButton(
                      onPressed: () async {
                        // Confirm before sending reset email
                        final userEmail = auth.currentUser?.email ?? '';
                        final confirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (confirmCtx) {
                            final cs2 = Theme.of(confirmCtx).colorScheme;
                            return Dialog(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20)),
                              insetPadding: const EdgeInsets.symmetric(
                                  horizontal: 32, vertical: 80),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    24, 28, 24, 20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Icon
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.orange
                                            .withValues(alpha: 0.12),
                                      ),
                                      child: const Icon(
                                          Icons.mark_email_unread_outlined,
                                          size: 24,
                                          color: Colors.orange),
                                    ),
                                    const SizedBox(height: 14),
                                    Text('Send Reset Email?',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: cs2.onSurface)),
                                    const SizedBox(height: 8),
                                    Text(
                                      'A password reset link will be sent to:\n$userEmail',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 13,
                                          height: 1.5,
                                          color: cs2.onSurface
                                              .withValues(alpha: 0.6)),
                                    ),
                                    const SizedBox(height: 24),
                                    Row(children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => Navigator.of(
                                                  confirmCtx)
                                              .pop(false),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets
                                                .symmetric(vertical: 13),
                                            side: BorderSide(
                                                color: cs2.outline
                                                    .withValues(alpha: 0.5)),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        12)),
                                          ),
                                          child: Text('Cancel',
                                              style: TextStyle(
                                                  color: cs2.onSurface
                                                      .withValues(alpha: 0.6),
                                                  fontWeight:
                                                      FontWeight.w600)),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () => Navigator.of(
                                                  confirmCtx)
                                              .pop(true),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.orange,
                                            padding: const EdgeInsets
                                                .symmetric(vertical: 13),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        12)),
                                          ),
                                          icon: const Icon(
                                              Icons.send_rounded,
                                              size: 16),
                                          label: const Text('Send',
                                              style: TextStyle(
                                                  fontWeight:
                                                      FontWeight.w700)),
                                        ),
                                      ),
                                    ]),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                        if (confirmed != true) return;
                        // Close the change-password dialog
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await auth.sendPasswordResetEmail(email: userEmail);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  '✉️ Reset link sent to $userEmail. Check your inbox.'),
                            ),
                          );
                        }
                      },
                      child: Text('Forgot Password?',
                          style: TextStyle(
                              color: cs.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13)),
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


  Widget buildProfileBody() {
    if (name == null || email == null || className == null) {
      return const Center(
        child: Text(
          "Login First",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.only(top: 45, left: 20, right: 20),
                height: MediaQuery.of(context).size.height / 4.3,
                width: MediaQuery.of(context).size.width,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.elliptical(
                        MediaQuery.of(context).size.width, 105),
                  ),
                ),
              ),
              Center(
                child: Container(
                  margin: EdgeInsets.only(
                      top: MediaQuery.of(context).size.height / 6.5),
                  child: Material(
                    elevation: 10,
                    borderRadius: BorderRadius.circular(60),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(60),
                      child: Image.asset(
                        "images/avatar.png",
                        height: 120,
                        width: 120,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 70),
                  child: Text(
                    name!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Poppin',
                    ),
                  ),
                ),
              ),
            ],
          ),
          infoRow(
            icon: Icons.person,
            title: "Name",
            value: name!,
            onEdit: () => editName(id!, name!),
          ),
          infoRow(
            icon: Icons.email,
            title: "Email",
            value: email!,
          ),
          infoRow(
            icon: Icons.person,
            title: "Class Name",
            value: className!,
          ),
          const SizedBox(height: 10),
          buildActionRow(
            icon: Icons.how_to_vote_outlined,
            label: "Your Voted List",
            onTap: () => votedList(context),
          ),
          const SizedBox(height: 10),
          buildActionRow(
            icon: Icons.settings,
            label: "Change Password",
            onTap: () => changePassword(context),
          ),
          const SizedBox(height: 10),
          buildActionRow(
            icon: Icons.edit_document,
            label: "Terms & Conditions",
            onTap: () => termsAndConditions(context),
          ),
          const SizedBox(height: 10),
          infoRow(
            icon: Icons.home,
            title: "Developed by Min Naing Paing Oo",
            value: "naingpaingoo@gmail.com",
          ),
          const SizedBox(height: 10),
          // buildActionRow(
          //   icon: Icons.delete,
          //   label: "Delete Account",
          //   onTap: () => deleteAccount(context),
          // ),
          // const SizedBox(height: 10),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: buildProfileBody(),
    );
  }

}