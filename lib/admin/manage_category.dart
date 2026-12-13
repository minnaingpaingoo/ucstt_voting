import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

/// Combined Add + Manage Category screen (with Category Code field).
class ManageCategory extends StatefulWidget {
  const ManageCategory({super.key});

  @override
  State<ManageCategory> createState() => _ManageCategoryState();
}

class _ManageCategoryState extends State<ManageCategory> {
  static const _kAccent = Color(0xFFF59E0B);

  // Add form
  final _addFormKey = GlobalKey<FormState>();
  final _addNameCtrl = TextEditingController();
  final _addCodeCtrl = TextEditingController();
  bool _adding = false;

  // Edit dialog
  final _editFormKey = GlobalKey<FormState>();
  final _editNameCtrl = TextEditingController();
  final _editCodeCtrl = TextEditingController();

  @override
  void dispose() {
    _addNameCtrl.dispose();
    _addCodeCtrl.dispose();
    _editNameCtrl.dispose();
    _editCodeCtrl.dispose();
    super.dispose();
  }

  // ── Add ──────────────────────────────────────────────────────────────────────
  Future<void> _addCategory() async {
    if (!_addFormKey.currentState!.validate()) return;
    setState(() => _adding = true);
    try {
      final code = _addCodeCtrl.text.trim();
      final name = _addNameCtrl.text.trim();

      // ── Duplicate checks ──────────────────────────────────────────────────
      if (await DatabaseMethods().categoryCodeExists(code)) {
        _showSnack('Category Code "$code" already exists.', isError: true, isWarning: true);
        return;
      }
      if (await DatabaseMethods().categoryNameExists(name)) {
        _showSnack('Category Name "$name" already exists.', isError: true, isWarning: true);
        return;
      }

      await DatabaseMethods().addCategory(name, code);
      _addNameCtrl.clear();
      _addCodeCtrl.clear();
      _showSnack('Category added!', isError: false);
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  // ── Edit ─────────────────────────────────────────────────────────────────────
  Future<void> _editCategory(DocumentSnapshot category) async {
    _editNameCtrl.text = category['CategoryName'] ?? '';
    _editCodeCtrl.text = category['CategoryCode'] ?? '';

    await showDialog(
      context: context,
      builder: (_) => _StyledDialog(
        title: 'Edit Category',
        content: Form(
          key: _editFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _editCodeCtrl,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Category Code',
                  prefixIcon: Icon(Icons.tag_rounded),
                  hintText: 'e.g. CAT-01',
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Code is required' : null,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _editNameCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Category Name',
                  prefixIcon: Icon(Icons.label_outline),
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Name is required' : null,
                textInputAction: TextInputAction.done,
              ),
            ],
          ),
        ),
        onConfirm: () async {
          if (_editFormKey.currentState!.validate()) {
            try {
              await DatabaseMethods().updateCategory(
                category.id,
                _editNameCtrl.text.trim(),
                _editCodeCtrl.text.trim(),
              );
              _editNameCtrl.clear();
              _editCodeCtrl.clear();
              if (context.mounted) Navigator.pop(context);
              _showSnack('Category updated!', isError: false);
            } catch (e) {
              _showSnack('Error: $e', isError: true);
            }
          }
        },
      ),
    );
  }

  // ── Delete ───────────────────────────────────────────────────────────────────
  Future<void> _deleteCategory(String id) async {
    // ── Guard: check for child selections first ───────────────────────────────
    try {
      final childSnap = await FirebaseFirestore.instance
          .collection('Categories')
          .doc(id)
          .collection('Selections')
          .limit(1)
          .get();

      if (childSnap.docs.isNotEmpty) {
        // Blocked — show info dialog
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: const Color(0xFF1A1A35),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.block_rounded,
                    color: Colors.redAccent, size: 22),
                const SizedBox(width: 10),
                Text('Cannot Delete',
                    style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700)),
              ],
            ),
            content: Text(
              'This category has existing selections.\n\n'
              'Please delete all selections under this category first, '
              'then try again.',
              style: GoogleFonts.inter(
                  color: Colors.white70, fontSize: 14, height: 1.5),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: Text('OK', style: GoogleFonts.inter()),
              ),
            ],
          ),
        );
        return; // abort deletion
      }
    } catch (e) {
      _showSnack('Error checking category: $e', isError: true);
      return;
    }

    // ── Safe to delete — show confirmation ────────────────────────────────────
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => const _ConfirmDialog(
        title: 'Delete Category',
        message:
            'Are you sure you want to delete this category? This cannot be undone.',
        confirmLabel: 'Delete',
        confirmColor: Colors.redAccent,
      ),
    );
    if (confirm == true) {
      try {
        await DatabaseMethods().deleteCategory(id);
        _showSnack('Category deleted!', isError: false);
      } catch (e) {
        _showSnack('Error: $e', isError: true);
      }
    }
  }

  void _showSnack(String msg, {required bool isError, bool isWarning = false}) {
    if (!mounted) return;
    final Color bg = isWarning
        ? Colors.orange.withValues(alpha: 0.15)
        : isError
            ? Colors.red.withValues(alpha: 0.15)
            : Colors.green.withValues(alpha: 0.15);
    final Color fg = isWarning
        ? Colors.orange
        : isError
            ? Colors.redAccent
            : Colors.greenAccent;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Row(
        children: [
          if (isWarning)
            const Icon(Icons.warning_amber_rounded,
                color: Colors.orange, size: 18)
          else if (isError)
            const Icon(Icons.error_outline_rounded,
                color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(msg,
                style: GoogleFonts.inter(color: fg)),
          ),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Add form ────────────────────────────────────────────────────────
        _buildAddForm(),

        Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),

        // ── List header ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 10),
          child: Text(
            'EXISTING CATEGORIES',
            style: GoogleFonts.inter(
              color: Colors.white38,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
            ),
          ),
        ),

        // ── Live list ────────────────────────────────────────────────────────
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildAddForm() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Form(
        key: _addFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.workspace_premium_rounded,
                      color: _kAccent, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'Add Category',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Code + Name in a row (Code first)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Code field
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _addCodeCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Code  e.g. CAT-01',
                      prefixIcon: Icon(Icons.tag_rounded),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Code is required'
                            : null,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 12),

                // Name field
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _addNameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Category name  e.g. King & Queen',
                      prefixIcon: Icon(Icons.label_outline),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Name is required'
                            : null,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _addCategory(),
                  ),
                ),
                const SizedBox(width: 12),

                // Add button
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _adding ? null : _addCategory,
                    icon: _adding
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                color: Colors.black, strokeWidth: 2))
                        : const Icon(Icons.add_rounded, size: 20),
                    label: Text('Add',
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('Categories')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: _kAccent));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text('Something went wrong',
                  style: GoogleFonts.inter(color: Colors.white38)));
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.workspace_premium_outlined,
                    size: 56, color: Colors.white12),
                const SizedBox(height: 12),
                Text('No categories yet.',
                    style: GoogleFonts.inter(color: Colors.white38)),
                const SizedBox(height: 6),
                Text('Add your first one above.',
                    style: GoogleFonts.inter(
                        color: Colors.white24, fontSize: 12)),
              ],
            ),
          );
        }

        // Sort client-side by CategoryCode (numeric if possible, else string)
        // Categories without a code sort to the end
        final docs = snapshot.data!.docs.toList()
          ..sort((a, b) {
            final aData = a.data() as Map?;
            final bData = b.data() as Map?;
            final aCode = (aData?.containsKey('CategoryCode') == true
                    ? aData!['CategoryCode']
                    : null) as String? ?? '';
            final bCode = (bData?.containsKey('CategoryCode') == true
                    ? bData!['CategoryCode']
                    : null) as String? ?? '';

            if (aCode.isEmpty && bCode.isEmpty) return 0;
            if (aCode.isEmpty) return 1;  // no code → end
            if (bCode.isEmpty) return -1; // no code → end

            final aNum = int.tryParse(aCode);
            final bNum = int.tryParse(bCode);
            if (aNum != null && bNum != null) return aNum.compareTo(bNum);
            return aCode.compareTo(bCode);
          });

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          itemCount: docs.length,
          itemBuilder: (_, i) {
            final cat = docs[i];
            return _CategoryRow(
              category: cat,
              index: i,
              onEdit: () => _editCategory(cat),
              onDelete: () => _deleteCategory(cat.id),
            );
          },
        );
      },
    );
  }
}

// ── Category row ──────────────────────────────────────────────────────────────
class _CategoryRow extends StatefulWidget {
  final DocumentSnapshot category;
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryRow({
    required this.category,
    required this.index,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
  static const _kCard = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _kBorder = Color(0xFF252550);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    final code = (cat.data() as Map?)?.containsKey('CategoryCode') == true
        ? cat['CategoryCode'] as String? ?? ''
        : '';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered
                ? _kAccent.withValues(alpha: 0.2)
                : _kBorder,
          ),
        ),
        child: Row(
          children: [
            // Index
            SizedBox(
              width: 28,
              child: Text(
                '${widget.index + 1}',
                style: GoogleFonts.inter(
                    color: Colors.white24,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 10),

            // Icon badge
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _kAccent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(Icons.workspace_premium_rounded,
                  color: _kAccent, size: 18),
            ),
            const SizedBox(width: 14),

            // Name
            Expanded(
              child: Text(
                cat['CategoryName'] ?? '',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),

            // Code chip
            if (code.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: _kAccent.withValues(alpha: 0.2)),
                ),
                child: Text(
                  code,
                  style: GoogleFonts.inter(
                    color: _kAccent.withValues(alpha: 0.9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],

            // Edit
            IconButton(
              icon: const Icon(Icons.edit_outlined,
                  color: Color(0xFF6366F1), size: 19),
              tooltip: 'Edit',
              onPressed: widget.onEdit,
            ),

            // Delete
            IconButton(
              icon: const Icon(Icons.delete_outline,
                  color: Colors.redAccent, size: 19),
              tooltip: 'Delete',
              onPressed: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Reusable styled dialog ────────────────────────────────────────────────────
class _StyledDialog extends StatelessWidget {
  final String title;
  final Widget content;
  final VoidCallback onConfirm;

  const _StyledDialog({
    required this.title,
    required this.content,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A35),
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(title,
          style: GoogleFonts.inter(
              color: Colors.white, fontWeight: FontWeight.w600)),
      content: content,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel',
              style: GoogleFonts.inter(color: Colors.white54)),
        ),
        ElevatedButton(
          onPressed: onConfirm,
          child: Text('Save', style: GoogleFonts.inter()),
        ),
      ],
    );
  }
}

// ── Reusable confirm dialog ───────────────────────────────────────────────────
class _ConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final Color confirmColor;

  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.confirmColor,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A35),
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(title,
          style: GoogleFonts.inter(
              color: Colors.white, fontWeight: FontWeight.w600)),
      content: Text(message,
          style: GoogleFonts.inter(color: Colors.white60, fontSize: 14)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('Cancel',
              style: GoogleFonts.inter(color: Colors.white54)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: confirmColor,
            foregroundColor: Colors.white,
          ),
          child: Text(confirmLabel, style: GoogleFonts.inter()),
        ),
      ],
    );
  }
}