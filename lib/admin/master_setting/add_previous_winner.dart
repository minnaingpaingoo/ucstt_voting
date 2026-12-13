import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ucstt_voting/services/database.dart';

/// Displays a card per Category.
/// - If a winner already exists → shows the winner in READ mode (edit / delete).
/// - If no winner yet → shows a compact "Add Winner" button that expands the form.
/// - Only ONE winner per category is allowed.
class AddPreviousWinner extends StatefulWidget {
  const AddPreviousWinner({super.key});

  @override
  State<AddPreviousWinner> createState() => _AddPreviousWinnerState();
}

class _AddPreviousWinnerState extends State<AddPreviousWinner> {
  static const _kAccent = Color(0xFFF59E0B);

  List<_WinnerEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .get();

    // Sort by CategoryCode (numeric-aware), no-code entries at end
    final catDocs = snap.docs.toList()
      ..sort((a, b) {
        final aCode = (a.data().containsKey('CategoryCode'))
            ? (a['CategoryCode'] as String? ?? '') : '';
        final bCode = (b.data().containsKey('CategoryCode'))
            ? (b['CategoryCode'] as String? ?? '') : '';
        if (aCode.isEmpty && bCode.isEmpty) return 0;
        if (aCode.isEmpty) return 1;
        if (bCode.isEmpty) return -1;
        final aNum = int.tryParse(aCode);
        final bNum = int.tryParse(bCode);
        if (aNum != null && bNum != null) return aNum.compareTo(bNum);
        return aCode.compareTo(bCode);
      });

    final futures = catDocs.map((cat) async {
      final existing =
          await DatabaseMethods().getCategoryPreviousWinner(cat.id);
      return _WinnerEntry(
        categoryId: cat.id,
        categoryName: cat['CategoryName'] as String,
        existingName: existing?['Name'] as String? ?? '',
        existingPrizeName: existing?['PrizeName'] as String? ?? '',
        existingImageUrl: existing?['Image'] as String? ?? '',
      );
    });

    final entries = await Future.wait(futures);
    if (mounted) {
      setState(() {
        _entries = entries;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    for (final e in _entries) {
      e.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: _kAccent))
          : _entries.isEmpty
              ? _buildEmpty()
              : _buildList(),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.category_outlined,
              size: 56, color: Colors.white12),
          const SizedBox(height: 12),
          Text('No categories found.',
              style: GoogleFonts.inter(color: Colors.white38)),
          const SizedBox(height: 6),
          Text('Create categories first in "Add Category".',
              style:
                  GoogleFonts.inter(color: Colors.white24, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildList() {
    return ListView.builder(
      padding: const EdgeInsets.all(24),
      itemCount: _entries.length,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: _CategoryWinnerCard(
          entry: _entries[i],
          onRefresh: _loadData,
        ),
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────
class _WinnerEntry {
  final String categoryId;
  final String categoryName;

  // Current saved winner (empty if none)
  String existingName;
  String existingPrizeName;
  String existingImageUrl;

  // Form controllers — only used during add/edit
  final TextEditingController nameCtrl;
  final TextEditingController prizeNameCtrl;
  XFile? imageFile;
  Uint8List? imageBytes;

  bool get hasWinner => existingName.isNotEmpty || existingImageUrl.isNotEmpty;

  _WinnerEntry({
    required this.categoryId,
    required this.categoryName,
    required this.existingName,
    required this.existingPrizeName,
    required this.existingImageUrl,
  })  : nameCtrl = TextEditingController(text: existingName),
        prizeNameCtrl = TextEditingController(text: existingPrizeName);

  void resetForm() {
    nameCtrl.text = existingName;
    prizeNameCtrl.text = existingPrizeName;
    imageFile = null;
    imageBytes = null;
  }

  void dispose() {
    nameCtrl.dispose();
    prizeNameCtrl.dispose();
  }
}

// ── Card modes ────────────────────────────────────────────────────────────────
enum _CardMode { view, add, edit }

// ── Per-category card ─────────────────────────────────────────────────────────
class _CategoryWinnerCard extends StatefulWidget {
  final _WinnerEntry entry;
  final VoidCallback onRefresh;

  const _CategoryWinnerCard({
    required this.entry,
    required this.onRefresh,
  });

  @override
  State<_CategoryWinnerCard> createState() => _CategoryWinnerCardState();
}

class _CategoryWinnerCardState extends State<_CategoryWinnerCard> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);

  late _CardMode _mode;
  bool _saving = false;
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  _WinnerEntry get e => widget.entry;

  @override
  void initState() {
    super.initState();
    _mode = e.hasWinner ? _CardMode.view : _CardMode.add;
  }

  Future<void> _pickImage() async {
    final img = await _picker.pickImage(source: ImageSource.gallery);
    if (img != null) {
      final bytes = await img.readAsBytes();
      setState(() {
        e.imageFile = img;
        e.imageBytes = bytes;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // Must have either a new picked image OR an existing URL
    final hasNewImage = e.imageBytes != null && e.imageFile != null;
    final hasExistingUrl = e.existingImageUrl.isNotEmpty;
    if (!hasNewImage && !hasExistingUrl) {
      _snack('Please select a photo.', error: true);
      return;
    }

    setState(() => _saving = true);
    try {
      String finalUrl = e.existingImageUrl;
      if (hasNewImage) {
        final uploaded = await DatabaseMethods().uploadImageToCloudinary(
          e.imageBytes!,
          e.imageFile!.name,
        );
        if (uploaded == null || uploaded.isEmpty) {
          _snack('Image upload failed. Please try again.', error: true);
          setState(() => _saving = false);
          return;
        }
        finalUrl = uploaded;
      }

      await DatabaseMethods().setCategoryPreviousWinner(
        e.categoryId,
        e.categoryName,
        e.nameCtrl.text.trim(),
        finalUrl,
        prizeName: e.prizeNameCtrl.text.trim(),
      );

      // Update local state
      e.existingName = e.nameCtrl.text.trim();
      e.existingPrizeName = e.prizeNameCtrl.text.trim();
      e.existingImageUrl = finalUrl;
      e.imageFile = null;
      e.imageBytes = null;

      _snack('${e.categoryName} winner saved!');
      setState(() => _mode = _CardMode.view);
    } catch (err) {
      _snack('Error: $err', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A35),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Remove winner?',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text(
            'Delete the previous winner for "${e.categoryName}"? This cannot be undone.',
            style: GoogleFonts.inter(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white60))),
          ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(context, true),
              child: Text('Delete',
                  style: GoogleFonts.inter(color: Colors.white))),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _saving = true);
    try {
      await DatabaseMethods().deleteCategoryPreviousWinner(e.categoryId);
      e.existingName = '';
      e.existingImageUrl = '';
      e.nameCtrl.clear();
      e.imageFile = null;
      e.imageBytes = null;
      _snack('${e.categoryName} winner removed.');
      setState(() => _mode = _CardMode.add);
    } catch (err) {
      _snack('Error: $err', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _cancelEdit() {
    e.resetForm();
    setState(() => _mode = _CardMode.view);
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: error
          ? Colors.red.withValues(alpha: 0.15)
          : Colors.green.withValues(alpha: 0.15),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Text(msg,
          style: GoogleFonts.inter(
              color: error ? Colors.redAccent : Colors.greenAccent)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _mode == _CardMode.view
              ? _kBorder
              : _kAccent.withValues(alpha: 0.3),
          width: _mode == _CardMode.view ? 1 : 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          _buildHeader(),
          // ── Body ──────────────────────────────────────────────────────────
          if (_mode == _CardMode.view)
            _buildViewMode()
          else
            _buildFormMode(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        border: Border(
            bottom:
                BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: Row(
        children: [
          // Category badge
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border:
                  Border.all(color: _kAccent.withValues(alpha: 0.3)),
            ),
            child: Text(e.categoryName,
                style: GoogleFonts.inter(
                    color: _kAccent,
                    fontWeight: FontWeight.w600,
                    fontSize: 12)),
          ),
          const SizedBox(width: 10),

          // Status chip
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: e.hasWinner
                  ? Colors.green.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: e.hasWinner
                        ? Colors.greenAccent
                        : Colors.white24,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  e.hasWinner ? 'Winner Set' : 'Empty',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: e.hasWinner
                        ? Colors.greenAccent
                        : Colors.white38,
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),
          if (_saving)
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    color: _kAccent, strokeWidth: 2)),
        ],
      ),
    );
  }

  // ── VIEW mode: shows saved winner with Edit + Delete ─────────────────────
  Widget _buildViewMode() {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          // Photo
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: e.existingImageUrl.isNotEmpty
                ? Image.network(
                    e.existingImageUrl,
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _photoPlaceholder(90),
                  )
                : _photoPlaceholder(90),
          ),
          const SizedBox(width: 16),

          // Name + buttons
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Prize',
                    style: GoogleFonts.inter(
                        color: Colors.white38, fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  e.existingPrizeName.isNotEmpty ? e.existingPrizeName : '—',
                  style: GoogleFonts.inter(
                    color: _kAccent,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text('Winner',
                    style: GoogleFonts.inter(
                        color: Colors.white38, fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  e.existingName.isNotEmpty ? e.existingName : '—',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _actionBtn(
                      icon: Icons.edit_rounded,
                      label: 'Edit',
                      color: const Color(0xFF6366F1),
                      onTap: () => setState(() {
                        e.nameCtrl.text = e.existingName;
                        e.prizeNameCtrl.text = e.existingPrizeName;
                        _mode = _CardMode.edit;
                      }),
                    ),
                    const SizedBox(width: 10),
                    _actionBtn(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      color: Colors.redAccent,
                      onTap: _saving ? null : _delete,
                      outlined: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── FORM mode: add or edit ────────────────────────────────────────────────
  Widget _buildFormMode() {
    final isEdit = _mode == _CardMode.edit;

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Photo picker
            GestureDetector(
              onTap: _pickImage,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: const Color(0xFF12122A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (e.imageBytes != null ||
                            (isEdit && e.existingImageUrl.isNotEmpty))
                        ? _kAccent.withValues(alpha: 0.5)
                        : _kBorder,
                    width: 1.5,
                  ),
                ),
                child: _buildPickerContent(isEdit),
              ),
            ),
            const SizedBox(width: 16),

            // Fields + buttons
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Prize Name',
                      style: GoogleFonts.inter(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                          fontSize: 12)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: e.prizeNameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'e.g. King, Best Actor…',
                      prefixIcon: Icon(Icons.star_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Winner Name',
                      style: GoogleFonts.inter(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                          fontSize: 12)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: e.nameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Enter winner\'s name',
                      prefixIcon: Icon(Icons.emoji_events_rounded),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Name is required'
                            : null,
                  ),
                  const SizedBox(height: 14),

                  // Save + Cancel
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      color: Colors.black,
                                      strokeWidth: 2))
                              : Icon(
                                  isEdit
                                      ? Icons.save_rounded
                                      : Icons.add_rounded,
                                  size: 18),
                          label: Text(
                            _saving
                                ? 'Saving…'
                                : isEdit
                                    ? 'Save Changes'
                                    : 'Add Winner',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      if (isEdit) ...[
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _saving ? null : _cancelEdit,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white54,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(
                                vertical: 14, horizontal: 14),
                          ),
                          child: Text('Cancel',
                              style: GoogleFonts.inter(fontSize: 13)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPickerContent(bool isEdit) {
    // New image selected
    if (e.imageBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(e.imageBytes!,
            fit: BoxFit.cover, width: 110, height: 110),
      );
    }
    // Edit mode — show existing image
    if (isEdit && e.existingImageUrl.isNotEmpty) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(e.existingImageUrl,
                fit: BoxFit.cover, width: 110, height: 110),
          ),
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.edit_rounded,
                  color: Colors.white, size: 12),
            ),
          ),
        ],
      );
    }
    // Empty
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.add_photo_alternate_outlined,
            color: Colors.white38, size: 26),
        const SizedBox(height: 6),
        Text('Upload',
            style: GoogleFonts.inter(color: Colors.white38, fontSize: 11)),
      ],
    );
  }

  Widget _photoPlaceholder(double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF12122A),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: const Icon(Icons.person_outline_rounded,
            color: Colors.white24, size: 36),
      );

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
    bool outlined = false,
  }) {
    if (outlined) {
      return OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.6)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        icon: Icon(icon, size: 16),
        label: Text(label, style: GoogleFonts.inter(fontSize: 12)),
      );
    }
    return ElevatedButton.icon(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.18),
        foregroundColor: color,
        elevation: 0,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      icon: Icon(icon, size: 16),
      label: Text(label, style: GoogleFonts.inter(fontSize: 12)),
    );
  }
}
