import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ucstt_voting/services/database.dart';

/// Combined Add + Manage Selection screen.
/// Left panel: add form. Right panel: live list with edit/delete/visibility.
class ManageSelection extends StatefulWidget {
  const ManageSelection({super.key});

  @override
  State<ManageSelection> createState() => _ManageSelectionState();
}

class _ManageSelectionState extends State<ManageSelection> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);

  // ── Add form state ───────────────────────────────────────────────────────────
  final _addFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  List<String> _categoryNames = []; // display names
  List<String> _categoryIds = []; // parallel list of ids
  String? _selectedCategoryName;
  bool _uploading = false;

  XFile? _addImageFile;
  Uint8List? _addImageBytes;

  // ── List state ───────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _selections = [];
  bool _listLoading = true;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadCategories(); // categories must load first (for dropdown)
    await _fetchSelections(); // then fetch & sort selections
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  // ── Data loaders ─────────────────────────────────────────────────────────────
  Future<void> _loadCategories() async {
    try {
      final snap =
          await FirebaseFirestore.instance.collection('Categories').get();
      // Sort by CategoryCode (numeric-aware), no-code entries at end
      final sorted = snap.docs.toList()
        ..sort((a, b) {
          final aCode = (a.data() as Map?)?.containsKey('CategoryCode') == true
              ? (a['CategoryCode'] as String? ?? '')
              : '';
          final bCode = (b.data() as Map?)?.containsKey('CategoryCode') == true
              ? (b['CategoryCode'] as String? ?? '')
              : '';
          if (aCode.isEmpty && bCode.isEmpty) return 0;
          if (aCode.isEmpty) return 1;
          if (bCode.isEmpty) return -1;
          final aNum = int.tryParse(aCode);
          final bNum = int.tryParse(bCode);
          if (aNum != null && bNum != null) return aNum.compareTo(bNum);
          return aCode.compareTo(bCode);
        });
      setState(() {
        _categoryNames =
            sorted.map((d) => d['CategoryName'] as String).toList();
        _categoryIds = sorted.map((d) => d.id).toList();
      });
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
  }

  Future<void> _fetchSelections() async {
    setState(() => _listLoading = true);
    try {
      final catSnap = await DatabaseMethods().getCategorySnapshot()
          as QuerySnapshot<Map<String, dynamic>>;

      final futures = catSnap.docs.map((cat) async {
        final selSnap = await DatabaseMethods().getSelectionSnapshot(cat.id)
            as QuerySnapshot<Map<String, dynamic>>;
        return selSnap.docs.map((doc) {
          final data = Map<String, dynamic>.from(doc.data());
          data['selectionId'] = doc.id;
          data['categoryId'] = cat.id;
          data['categoryName'] = cat['CategoryName'];
          return data;
        }).toList();
      });

      final nested = await Future.wait(futures);
      final items = nested.expand((l) => l).toList();

      // ── Sort: CategoryCode (numeric-aware) → SelectionCode (numeric-aware) ──
      // Build CategoryCode lookup from catSnap directly (avoids race condition)
      final catCodeMap = <String, String>{};
      for (final cat in catSnap.docs) {
        final data = cat.data();
        catCodeMap[cat.id] = data.containsKey('CategoryCode')
            ? (data['CategoryCode'] as String? ?? '')
            : '';
      }

      int cmpCode(String a, String b) {
        if (a.isEmpty && b.isEmpty) return 0;
        if (a.isEmpty) return 1;
        if (b.isEmpty) return -1;
        final an = int.tryParse(a);
        final bn = int.tryParse(b);
        if (an != null && bn != null) return an.compareTo(bn);
        return a.compareTo(b);
      }

      items.sort((a, b) {
        final catCmp = cmpCode(
          catCodeMap[a['categoryId']] ?? '',
          catCodeMap[b['categoryId']] ?? '',
        );
        if (catCmp != 0) return catCmp;

        final aSelCode = int.tryParse((a['Code'] ?? '').toString().trim());
        final bSelCode = int.tryParse((b['Code'] ?? '').toString().trim());
        if (aSelCode != null && bSelCode != null) {
          return aSelCode.compareTo(bSelCode);
        }
        return (a['Code'] ?? '')
            .toString()
            .compareTo((b['Code'] ?? '').toString());
      });

      if (mounted) {
        setState(() {
          _selections = items;
          _listLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching selections: $e');
      if (mounted) setState(() => _listLoading = false);
    }
  }

  // ── Add form actions ─────────────────────────────────────────────────────────
  Future<void> _pickAddImage() async {
    final img = await _picker.pickImage(source: ImageSource.gallery);
    if (img != null) {
      final bytes = await img.readAsBytes();
      setState(() {
        _addImageFile = img;
        _addImageBytes = bytes;
      });
    }
  }

  Future<void> _submitAdd() async {
    if (!_addFormKey.currentState!.validate()) return;
    if (_addImageFile == null || _addImageBytes == null) {
      _snack('Please select a photo first.', error: true);
      return;
    }
    setState(() => _uploading = true);
    try {
      // Get categoryId from name
      final idx = _categoryNames.indexOf(_selectedCategoryName!);
      final categoryId = _categoryIds[idx];
      final code = _codeCtrl.text.trim();

      // ── Duplicate checks ──────────────────────────────────────────────────
      final name = _nameCtrl.text.trim();

      final codeExists =
          await DatabaseMethods().selectionCodeExists(categoryId, code);
      if (codeExists) {
        _snack('Selection Code "$code" already exists in this category.',
            error: true, isWarning: true);
        return;
      }

      final nameExists =
          await DatabaseMethods().selectionNameExists(categoryId, name);
      if (nameExists) {
        _snack('Selection Name "$name" already exists in this category.',
            error: true, isWarning: true);
        return;
      }

      final url = await DatabaseMethods().uploadImageToCloudinary(
        _addImageBytes!,
        _addImageFile!.name,
      );
      if (url == null || url.isEmpty) {
        _snack('Image upload failed.', error: true);
        return;
      }

      await DatabaseMethods().addSelection({
        'Image': url,
        'Name': name,
        'Code': code,
        'Details': _detailsCtrl.text.trim(),
        'isVisible': true,
        'Votes': 0,
      }, categoryId);

      _snack('Selection added!', error: false);
      _resetAddForm();
      await _fetchSelections();
    } catch (e) {
      _snack('Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _resetAddForm() {
    _nameCtrl.clear();
    _codeCtrl.clear();
    _detailsCtrl.clear();
    setState(() {
      _addImageFile = null;
      _addImageBytes = null;
      _selectedCategoryName = null;
    });
  }

  // ── List actions ─────────────────────────────────────────────────────────────
  Future<void> _toggleVisibility(
      String catId, String selId, bool current) async {
    await DatabaseMethods().updateSelectionVisibility(catId, selId, !current);
    await _fetchSelections();
  }

  Future<void> _deleteSelection(
      String catId, String selId, bool isVisible) async {
    try {
      // ── Guard: only block deletion when toggle is ON and votes exist ────────
      final hasVotes =
          isVisible && await DatabaseMethods().selectionHasVotes(catId, selId);
      if (hasVotes) {
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: const Color(0xFF1A1A35),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.how_to_vote_rounded,
                    color: Colors.redAccent, size: 22),
                const SizedBox(width: 10),
                Text('Cannot Delete',
                    style: GoogleFonts.inter(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ],
            ),
            content: Text(
              'This selection has already received votes.\n\n'
              'Deleting it would corrupt the voting records. '
              'Please turn off the toggle before making changes.',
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
        return;
      }

      final ok = await _confirmDialog(
        title: 'Delete Selection',
        message: 'Delete this selection? This cannot be undone.',
        confirmLabel: 'Delete',
        confirmColor: Colors.redAccent,
      );
      if (ok != true) return;
      await DatabaseMethods().deleteSelection(catId, selId);
      _snack('Deleted successfully.', error: false);
      await _fetchSelections();
    } catch (e) {
      _snack('Error: $e', error: true);
    }
  }

  Future<void> _editSelection(Map<String, dynamic> sel) async {
    final fKey = GlobalKey<FormState>();
    final nameC = TextEditingController(text: sel['Name']);
    final codeC = TextEditingController(text: (sel['Code'] ?? '').toString());
    final detC = TextEditingController(text: (sel['Details'] ?? '').toString());

    String? catId = sel['categoryId'];
    String? imageUrl = sel['Image'];
    XFile? newFile;
    Uint8List? newBytes;

    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: _kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Edit Selection',
              style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: fKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Photo
                    GestureDetector(
                      onTap: () async {
                        final img = await _picker.pickImage(
                            source: ImageSource.gallery);
                        if (img != null) {
                          final b = await img.readAsBytes();
                          setDlg(() {
                            newFile = img;
                            newBytes = b;
                          });
                        }
                      },
                      child: Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            children: [
                              newBytes != null
                                  ? Image.memory(newBytes!,
                                      width: 120,
                                      height: 120,
                                      fit: BoxFit.cover)
                                  : (imageUrl != null && imageUrl.isNotEmpty)
                                      ? Image.network(imageUrl,
                                          width: 120,
                                          height: 120,
                                          fit: BoxFit.cover)
                                      : Container(
                                          width: 120,
                                          height: 120,
                                          color: const Color(0xFF12122A),
                                          child: const Icon(
                                              Icons
                                                  .add_photo_alternate_outlined,
                                              color: Colors.white38,
                                              size: 36)),
                              Positioned(
                                bottom: 4,
                                right: 4,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(6)),
                                  child: const Icon(Icons.edit_rounded,
                                      color: Colors.white, size: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _dlgField(nameC, 'Name',
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null),
                    const SizedBox(height: 12),
                    _dlgField(codeC, 'Code No.',
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null),
                    const SizedBox(height: 12),
                    _dlgField(detC, 'Info Details',
                        maxLines: 3,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null),
                    const SizedBox(height: 12),
                    // Category dropdown
                    DropdownButtonFormField<String>(
                      initialValue: catId,
                      dropdownColor: _kCard,
                      style:
                          GoogleFonts.inter(color: Colors.white, fontSize: 14),
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: List.generate(
                        _categoryIds.length,
                        (i) => DropdownMenuItem(
                          value: _categoryIds[i],
                          child: Text(_categoryNames[i],
                              style: GoogleFonts.inter(color: Colors.white)),
                        ),
                      ),
                      onChanged: (v) => catId = v,
                      validator: (v) =>
                          v == null ? 'Please select a category' : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!fKey.currentState!.validate()) return;
                      setDlg(() => saving = true);
                      try {
                        String finalUrl = imageUrl ?? '';
                        final oldUrl = imageUrl ??
                            ''; // capture before potential overwrite
                        if (newFile != null && newBytes != null) {
                          final up = await DatabaseMethods()
                              .uploadImageToCloudinary(
                                  newBytes!, newFile!.name);
                          if (up != null && up.isNotEmpty) {
                            finalUrl = up;
                          }
                        }
                        await DatabaseMethods().updateSelection(
                          catId!,
                          sel['selectionId'],
                          nameC.text.trim(),
                          codeC.text.trim(),
                          detC.text.trim(),
                          finalUrl,
                          oldImageUrl: oldUrl,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _snack('Updated!', error: false);
                        await _fetchSelections();
                      } catch (e) {
                        _snack('Error: $e', error: true);
                      } finally {
                        setDlg(() => saving = false);
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          color: Colors.black, strokeWidth: 2))
                  : Text('Save', style: GoogleFonts.inter()),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────
  Widget _dlgField(
    TextEditingController ctrl,
    String label, {
    int maxLines = 1,
    String? Function(String?)? validator,
  }) =>
      TextFormField(
        controller: ctrl,
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(labelText: label),
        validator: validator,
      );

  Future<bool?> _confirmDialog({
    required String title,
    required String message,
    required String confirmLabel,
    required Color confirmColor,
  }) =>
      showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(title,
              style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.w700)),
          content:
              Text(message, style: GoogleFonts.inter(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: confirmColor, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirmLabel, style: GoogleFonts.inter()),
            ),
          ],
        ),
      );

  void _snack(String msg, {required bool error, bool isWarning = false}) {
    if (!mounted) return;
    final Color bg = isWarning
        ? Colors.orange.withValues(alpha: 0.15)
        : error
            ? Colors.red.withValues(alpha: 0.15)
            : Colors.green.withValues(alpha: 0.15);
    final Color fg = isWarning
        ? Colors.orange
        : error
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
          else if (error)
            const Icon(Icons.error_outline_rounded,
                color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(msg, style: GoogleFonts.inter(color: fg)),
          ),
        ],
      ),
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width > 1100;

    if (isWide) {
      // Wide: two-panel side-by-side
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left — add form
          SizedBox(
            width: 360,
            child: _buildAddForm(),
          ),
          VerticalDivider(
              color: Colors.white.withValues(alpha: 0.06), width: 1),
          // Right — list
          Expanded(child: _buildList()),
        ],
      );
    } else {
      // Narrow: stacked
      return Column(
        children: [
          _buildAddForm(),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
          Expanded(child: _buildList()),
        ],
      );
    }
  }

  // ── Add form ─────────────────────────────────────────────────────────────────
  Widget _buildAddForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Form(
        key: _addFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.add_box_rounded,
                      color: _kAccent, size: 20),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add Selection',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    Text('New candidate entry',
                        style: GoogleFonts.inter(
                            color: Colors.white38, fontSize: 11)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Photo picker
            _label('Photo'),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickAddImage,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    color: _addImageBytes != null ? Colors.transparent : _kCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _addImageBytes != null
                          ? _kAccent.withValues(alpha: 0.5)
                          : _kBorder,
                      width: 1.5,
                    ),
                  ),
                  child: _addImageBytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(_addImageBytes!,
                              fit: BoxFit.cover, width: 130, height: 130),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.add_photo_alternate_outlined,
                                color: Colors.white38, size: 30),
                            const SizedBox(height: 8),
                            Text('Upload Photo',
                                style: GoogleFonts.inter(
                                    color: Colors.white38, fontSize: 12)),
                          ],
                        ),
                ),
              ),
            ),
            if (_addImageBytes != null) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _addImageFile = null;
                    _addImageBytes = null;
                  }),
                  icon: const Icon(Icons.close_rounded,
                      size: 14, color: Colors.white38),
                  label: Text('Remove',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 11)),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Name
            _label('Name'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Selection name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),

            // Code
            _label('Code No.'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _codeCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Code number',
                prefixIcon: Icon(Icons.tag_rounded),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),

            // Details
            _label('Info Details'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _detailsCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Candidate bio or details…',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 40),
                  child: Icon(Icons.notes_rounded),
                ),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),

            // Category
            _label('Category'),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategoryName,
              dropdownColor: _kCard,
              style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
              icon: const Icon(Icons.keyboard_arrow_down_rounded,
                  color: Colors.white38),
              decoration: const InputDecoration(
                hintText: 'Select category',
                prefixIcon: Icon(Icons.workspace_premium_rounded),
              ),
              items: _categoryNames
                  .map((c) => DropdownMenuItem(
                        value: c,
                        child: Text(c,
                            style: GoogleFonts.inter(
                                color: Colors.white, fontSize: 13)),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => _selectedCategoryName = v),
              validator: (v) => v == null ? 'Please select a category' : null,
            ),
            const SizedBox(height: 22),

            // Submit
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _uploading ? null : _submitAdd,
                icon: _uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.black, strokeWidth: 2))
                    : const Icon(Icons.cloud_upload_rounded, size: 18),
                label: Text(
                  _uploading ? 'Uploading…' : 'Add Selection',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ── Selection list ────────────────────────────────────────────────────────────
  Widget _buildList() {
    if (_listLoading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    if (_selections.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.how_to_vote_outlined,
                size: 56, color: Colors.white12),
            const SizedBox(height: 12),
            Text('No selections yet.',
                style: GoogleFonts.inter(color: Colors.white38)),
            const SizedBox(height: 6),
            Text('Add your first one using the form.',
                style: GoogleFonts.inter(color: Colors.white24, fontSize: 12)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // List header with count + refresh
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
          child: Row(
            children: [
              Text(
                'All Selections',
                style: GoogleFonts.inter(
                  color: Colors.white38,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('${_selections.length}',
                    style: GoogleFonts.inter(
                        color: _kAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.refresh_rounded,
                    color: Colors.white38, size: 18),
                tooltip: 'Refresh',
                onPressed: _fetchSelections,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: _selections.length,
            itemBuilder: (_, i) => _SelectionRow(
              data: _selections[i],
              onEdit: () => _editSelection(_selections[i]),
              onDelete: () => _deleteSelection(
                  _selections[i]['categoryId'],
                  _selections[i]['selectionId'],
                  _selections[i]['isVisible'] ?? true),
              onToggle: () => _toggleVisibility(
                  _selections[i]['categoryId'],
                  _selections[i]['selectionId'],
                  _selections[i]['isVisible'] ?? true),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(String text) => Text(
        text,
        style: GoogleFonts.inter(
          color: Colors.white70,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      );
}

// ── Selection row card ────────────────────────────────────────────────────────
class _SelectionRow extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggle;

  const _SelectionRow({
    required this.data,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  @override
  State<_SelectionRow> createState() => _SelectionRowState();
}

class _SelectionRowState extends State<_SelectionRow> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final visible = d['isVisible'] ?? true;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered ? _kAccent.withValues(alpha: 0.2) : _kBorder,
          ),
        ),
        child: Row(
          children: [
            // Photo
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: (d['Image'] != null && (d['Image'] as String).isNotEmpty)
                  ? Image.network(d['Image'],
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _photoPlaceholder())
                  : _photoPlaceholder(),
            ),
            const SizedBox(width: 12),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        d['Name'] ?? '—',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Code badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '#${d['Code'] ?? ''}',
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // Category chip
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: _kAccent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      d['categoryName'] ?? '',
                      style: GoogleFonts.inter(
                          color: _kAccent.withValues(alpha: 0.8),
                          fontSize: 10,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),

            // Visibility switch
            Transform.scale(
              scale: 0.8,
              child: Switch(
                value: visible,
                onChanged: (_) => widget.onToggle(),
                activeThumbColor: Colors.greenAccent,
                inactiveThumbColor: Colors.white24,
                inactiveTrackColor: Colors.white12,
              ),
            ),

            // Edit
            IconButton(
              icon: const Icon(Icons.edit_outlined,
                  color: Color(0xFF6366F1), size: 18),
              tooltip: 'Edit',
              onPressed: widget.onEdit,
            ),

            // Delete
            IconButton(
              icon: const Icon(Icons.delete_outline,
                  color: Colors.redAccent, size: 18),
              tooltip: 'Delete',
              onPressed: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoPlaceholder() => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFF12122A),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.person_outline_rounded,
            color: Colors.white24, size: 24),
      );
}
