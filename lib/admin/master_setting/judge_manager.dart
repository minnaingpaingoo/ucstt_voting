import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Judge Manager
//
// Creates Firebase Auth accounts for judges WITHOUT signing out the admin.
// Technique: secondary FirebaseApp instance — creates the user in Auth,
// stores to Judges collection, then disposes the secondary app.
// ─────────────────────────────────────────────────────────────────────────────

class JudgeManager extends StatefulWidget {
  const JudgeManager({super.key});
  @override
  State<JudgeManager> createState() => _JudgeManagerState();
}

class _JudgeManagerState extends State<JudgeManager> {
  // ── Palette ───────────────────────────────────────────────────────────────
  static const _kBg     = Color(0xFF0D0D1A);
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _kGreen  = Color(0xFF10B981);
  static const _kRed    = Color(0xFFEF4444);
  static const _kViolet = Color(0xFF8B5CF6);

  // ── Form state ────────────────────────────────────────────────────────────
  final _formKey      = GlobalKey<FormState>();
  final _nameCtrl     = TextEditingController();
  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  bool  _showPass     = false;
  bool  _creating     = false;
  bool  _showForm     = false;
  String? _formError;

  // ── Edit dialog ───────────────────────────────────────────────────────────
  bool _editLoading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  // ── Create judge via secondary Firebase App ───────────────────────────────
  Future<void> _createJudge() async {
    if (!_formKey.currentState!.validate()) return;

    final name  = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass  = _passCtrl.text.trim();

    setState(() { _creating = true; _formError = null; });

    FirebaseApp? secondaryApp;
    try {
      // ── Step 1: Secondary app so admin stays signed in ────────────────────
      secondaryApp = await Firebase.initializeApp(
        name:    'judgeCreator_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      // ── Step 2: Create Firebase Auth user ─────────────────────────────────
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email:    email,
        password: pass,
      );
      final uid = cred.user!.uid;

      // ── Step 3: Immediately sign out of secondary app ─────────────────────
      await secondaryAuth.signOut();

      // ── Step 4: Write Firestore record ────────────────────────────────────
      await DatabaseMethods().createJudge(uid, name, email);

      // ── Step 5: Clean up secondary app ────────────────────────────────────
      await secondaryApp.delete();
      secondaryApp = null;

      // ── Reset form ────────────────────────────────────────────────────────
      _nameCtrl.clear();
      _emailCtrl.clear();
      _passCtrl.clear();
      if (!mounted) return;
      setState(() { _creating = false; _showForm = false; });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Judge "$name" created successfully!',
            style: GoogleFonts.inter(color: Colors.white)),
        backgroundColor: _kGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } on FirebaseAuthException catch (e) {
      await secondaryApp?.delete();
      if (!mounted) return;
      setState(() {
        _creating  = false;
        _formError = _authErrorMessage(e.code);
      });
    } catch (e) {
      await secondaryApp?.delete();
      if (!mounted) return;
      setState(() { _creating = false; _formError = e.toString(); });
    }
  }

  String _authErrorMessage(String code) {
    switch (code) {
      case 'email-already-in-use': return 'This email is already registered.';
      case 'invalid-email':        return 'Please enter a valid email address.';
      case 'weak-password':        return 'Password must be at least 6 characters.';
      default:                     return 'Error: $code';
    }
  }

  // ── Delete judge ──────────────────────────────────────────────────────────
  // Note: Firebase Auth user is NOT deleted from client (requires Admin SDK).
  // The Firestore record is deleted, so the judge can no longer pass role check.
  Future<void> _deleteJudge(String uid, String name) async {
    final ok = await showDialog<bool>(context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Remove Judge', style: GoogleFonts.inter(
            color: Colors.white, fontWeight: FontWeight.w700)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.person_remove_rounded, color: _kRed, size: 40),
          const SizedBox(height: 12),
          Text('Remove "$name" as judge?',
              style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('Their Firestore record will be deleted. '
               'They will no longer be able to log in as a judge.',
              style: GoogleFonts.inter(color: Colors.white38, fontSize: 12),
              textAlign: TextAlign.center),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel', style: GoogleFonts.inter(color: Colors.white54))),
          ElevatedButton(onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: _kRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('Remove', style: GoogleFonts.inter(fontWeight: FontWeight.w700))),
        ],
      ));
    if (ok == true) {
      await DatabaseMethods().deleteJudge(uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Judge "$name" removed.',
              style: GoogleFonts.inter(color: Colors.white)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    }
  }

  // ── Edit name dialog ──────────────────────────────────────────────────────
  Future<void> _editJudge(String uid, String currentName) async {
    final ctrl = TextEditingController(text: currentName);
    final ok   = await showDialog<bool>(context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit Judge Name', style: GoogleFonts.inter(
            color: Colors.white, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Name',
            hintStyle: GoogleFonts.inter(color: Colors.white24),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.05),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _kAccent, width: 1.5)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel', style: GoogleFonts.inter(color: Colors.white54))),
          ElevatedButton(onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: _kAccent,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('Save', style: GoogleFonts.inter(fontWeight: FontWeight.w700))),
        ],
      ));
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      setState(() => _editLoading = true);
      await DatabaseMethods().updateJudge(uid, name: ctrl.text.trim());
      setState(() => _editLoading = false);
    }
    ctrl.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kBg,
      child: Column(children: [
        _buildHeader(),
        if (_showForm) _buildCreateForm(),
        Expanded(child: _buildJudgeList()),
      ]),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() => Container(
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
    child: Row(children: [
      Container(padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: _kViolet.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.gavel_rounded, color: _kViolet, size: 22)),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Judge Manager', style: GoogleFonts.inter(
            color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        Text('Create judge accounts with Firebase Auth + Firestore.',
            style: GoogleFonts.inter(color: Colors.white38, fontSize: 12)),
      ])),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _showForm
            ? OutlinedButton.icon(
                key: const ValueKey('cancel'),
                onPressed: () => setState(() { _showForm = false; _formError = null; }),
                icon: const Icon(Icons.close_rounded, size: 15),
                label: Text('Cancel', style: GoogleFonts.inter(fontSize: 13)),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white54,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)))
            : ElevatedButton.icon(
                key: const ValueKey('add'),
                onPressed: () => setState(() => _showForm = true),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text('Add Judge', style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700, fontSize: 13)),
                style: ElevatedButton.styleFrom(backgroundColor: _kViolet,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
      ),
    ]),
  );

  // ── Create form ───────────────────────────────────────────────────────────

  Widget _buildCreateForm() => AnimatedSize(
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
    child: Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kViolet.withValues(alpha: 0.35)),
      ),
      child: Form(key: _formKey, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(width: 8, height: 8,
              decoration: const BoxDecoration(color: _kViolet, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text('New Judge Account', style: GoogleFonts.inter(
                color: _kViolet, fontSize: 13, fontWeight: FontWeight.w700)),
            const Spacer(),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: _kGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _kGreen.withValues(alpha: 0.3))),
              child: Text('Auth + Firestore', style: GoogleFonts.inter(
                  color: _kGreen, fontSize: 10, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 16),

          // Fields row
          LayoutBuilder(builder: (ctx, box) {
            final wide = box.maxWidth > 560;
            final nameField  = _formField(_nameCtrl, 'Full Name', Icons.person_rounded,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null);
            final emailField = _formField(_emailCtrl, 'Email Address', Icons.email_rounded,
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Required';
                  if (!v.contains('@')) return 'Invalid email';
                  return null;
                });
            final passField  = _passField();

            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: nameField),
                    const SizedBox(width: 12),
                    Expanded(child: emailField),
                    const SizedBox(width: 12),
                    Expanded(child: passField),
                  ])
                : Column(children: [
                    nameField, const SizedBox(height: 10),
                    emailField, const SizedBox(height: 10),
                    passField,
                  ]);
          }),

          // Error message
          if (_formError != null) ...[
            const SizedBox(height: 10),
            Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: _kRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kRed.withValues(alpha: 0.3))),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: _kRed, size: 14),
                const SizedBox(width: 8),
                Expanded(child: Text(_formError!, style: GoogleFonts.inter(
                    color: _kRed, fontSize: 12))),
              ])),
          ],

          const SizedBox(height: 16),
          Row(children: [
            // Info note
            Expanded(child: Text(
              'Admin session stays active — judge is created via a secondary app instance.',
              style: GoogleFonts.inter(color: Colors.white24, fontSize: 10),
            )),
            const SizedBox(width: 16),
            // Create button
            _creating
                ? Row(children: [
                    const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _kViolet)),
                    const SizedBox(width: 10),
                    Text('Creating account...', style: GoogleFonts.inter(
                        color: Colors.white38, fontSize: 12)),
                  ])
                : ElevatedButton.icon(
                    onPressed: _createJudge,
                    icon: const Icon(Icons.person_add_rounded, size: 16),
                    label: Text('Create Judge', style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                    style: ElevatedButton.styleFrom(backgroundColor: _kViolet,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)))),
          ]),
        ],
      )),
    ),
  );

  // ── Judge list ────────────────────────────────────────────────────────────

  Widget _buildJudgeList() => StreamBuilder<QuerySnapshot>(
    stream: DatabaseMethods().getJudgesStream(),
    builder: (ctx, snap) {
      if (snap.connectionState == ConnectionState.waiting || _editLoading) {
        return const Center(child: CircularProgressIndicator(color: _kViolet, strokeWidth: 2));
      }
      final docs = snap.data?.docs ?? [];
      if (docs.isEmpty) {
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.gavel_rounded, color: Colors.white.withValues(alpha: 0.08), size: 64),
          const SizedBox(height: 16),
          Text('No judges yet.', style: GoogleFonts.inter(
              color: Colors.white24, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('Click "Add Judge" to create the first judge account.',
              style: GoogleFonts.inter(color: Colors.white12, fontSize: 12)),
        ]));
      }
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        itemCount: docs.length,
        itemBuilder: (_, i) => _judgeCard(docs[i]),
      );
    },
  );

  Widget _judgeCard(QueryDocumentSnapshot doc) {
    final d    = doc.data() as Map<String, dynamic>;
    final name  = d['name']  as String? ?? '—';
    final email = d['email'] as String? ?? '—';
    final createdAt = d['createdAt'] as Timestamp?;

    // Avatar letter
    final letter = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(children: [
        // Avatar
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              _kViolet.withValues(alpha: 0.7),
              _kViolet.withValues(alpha: 0.3),
            ]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(child: Text(letter, style: GoogleFonts.inter(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800))),
        ),
        const SizedBox(width: 14),

        // Info
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: GoogleFonts.inter(
              color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Row(children: [
            const Icon(Icons.email_rounded, color: Colors.white24, size: 12),
            const SizedBox(width: 4),
            Text(email, style: GoogleFonts.inter(color: Colors.white38, fontSize: 12)),
          ]),
          if (createdAt != null) ...[
            const SizedBox(height: 2),
            Row(children: [
              const Icon(Icons.access_time_rounded, color: Colors.white12, size: 11),
              const SizedBox(width: 4),
              Text(_formatDate(createdAt.toDate()),
                  style: GoogleFonts.inter(color: Colors.white24, fontSize: 10)),
            ]),
          ],
        ])),

        // Role badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _kViolet.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _kViolet.withValues(alpha: 0.35)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.gavel_rounded, color: _kViolet, size: 11),
            const SizedBox(width: 4),
            Text('Judge', style: GoogleFonts.inter(
                color: _kViolet, fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        ),

        const SizedBox(width: 8),

        // Actions
        PopupMenuButton<String>(
          color: const Color(0xFF1E1E3A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white38, size: 18),
          onSelected: (val) {
            if (val == 'edit')   _editJudge(doc.id, name);
            if (val == 'delete') _deleteJudge(doc.id, name);
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Row(children: [
              const Icon(Icons.edit_rounded, color: Colors.white54, size: 16),
              const SizedBox(width: 10),
              Text('Edit Name', style: GoogleFonts.inter(color: Colors.white70, fontSize: 13)),
            ])),
            PopupMenuItem(value: 'delete', child: Row(children: [
              const Icon(Icons.person_remove_rounded, color: _kRed, size: 16),
              const SizedBox(width: 10),
              Text('Remove', style: GoogleFonts.inter(color: _kRed, fontSize: 13)),
            ])),
          ],
        ),
      ]),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _formatDate(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun',
                    'Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  Widget _formField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) =>
      TextFormField(
        controller:   ctrl,
        keyboardType: keyboardType,
        validator:    validator,
        style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
        decoration: _inputDecoration(hint, icon),
      );

  Widget _passField() => StatefulBuilder(
    builder: (_, setInner) => TextFormField(
      controller:  _passCtrl,
      obscureText: !_showPass,
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'Required';
        if (v.length < 6) return 'Min 6 characters';
        return null;
      },
      style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
      decoration: _inputDecoration('Password', Icons.lock_rounded).copyWith(
        suffixIcon: IconButton(
          icon: Icon(_showPass ? Icons.visibility_off_rounded : Icons.visibility_rounded,
              color: Colors.white24, size: 18),
          onPressed: () {
            setState(() => _showPass = !_showPass);
            setInner(() {});
          },
        ),
      ),
    ),
  );

  InputDecoration _inputDecoration(String hint, IconData icon) => InputDecoration(
    hintText:  hint,
    hintStyle: GoogleFonts.inter(color: Colors.white24, fontSize: 13),
    prefixIcon: Icon(icon, color: Colors.white38, size: 18),
    filled:     true,
    fillColor:  Colors.white.withValues(alpha: 0.05),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _kViolet, width: 1.5)),
    errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _kRed, width: 1.2)),
    focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _kRed, width: 1.5)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}