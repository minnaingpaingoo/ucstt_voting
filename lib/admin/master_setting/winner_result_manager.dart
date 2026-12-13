import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

/// Winner Result Manager — shows the import UI directly, no tabs.
class WinnerResultManager extends StatelessWidget {
  const WinnerResultManager({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0D0D1A),
      body: _ImportTab(),
    );
  }
}

// ---------------------------------------------------------------------------
// Data model — 1 title = 1 winner
// ---------------------------------------------------------------------------
class _TitleEntry {
  final String title;

  String? winnerCategoryId;
  String? winnerCategoryName;
  String? winnerName;
  String? winnerCode;
  String? winnerImage;

  List<Map<String, String>> selections = [];
  bool loadingSelections = false;

  String? pickedCategoryId;
  String? pickedCategoryName;
  String? pickedName;
  String? pickedCode;
  String? pickedImage;
  bool expanded = false;
  bool saving   = false;

  bool get hasWinner => winnerName != null && winnerName!.isNotEmpty;

  _TitleEntry({
    required this.title,
    this.winnerCategoryId,
    this.winnerCategoryName,
    this.winnerName,
    this.winnerCode,
    this.winnerImage,
  });
}

// ---------------------------------------------------------------------------
// Import Tab — one card per title
// ---------------------------------------------------------------------------
class _ImportTab extends StatefulWidget {
  const _ImportTab();
  @override
  State<_ImportTab> createState() => _ImportTabState();
}

class _ImportTabState extends State<_ImportTab> {
  static const _kBg     = Color(0xFF0D0D1A);
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _titlesDoc = 'WinnerTitles';

  List<String> _titles = [];
  // Each entry: {'id', 'name', 'code'}
  List<Map<String, String>> _allCategories = [];
  List<_TitleEntry> _entries = [];
  bool _loading = true;

  bool _titlesExpanded = false;
  final _titleCtrl = TextEditingController();
  bool _addingTitle = false;

  // Event-type gate
  bool _isTwoRound   = false;
  String _scoringMode = 'judges_only'; // 'judges_only' | 'both'
  StreamSubscription<DocumentSnapshot>? _eventCfgSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    _eventCfgSub = DatabaseMethods().getEventConfigStream().listen((snap) {
      if (!mounted) return;
      final data = snap.data() as Map<String, dynamic>?;
      final v  = (data?['eventType']         ?? 'one_round')    == 'two_round';
      final sm = (data?['round2ScoringMode'] ?? 'judges_only') as String;
      setState(() { if (v != _isTwoRound) _isTwoRound = v; _scoringMode = sm; });
    });
  }

  @override
  void dispose() {
    _eventCfgSub?.cancel();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final titlesSnap = await FirebaseFirestore.instance
          .collection('Settings').doc(_titlesDoc).get();
      final storedTitles = titlesSnap.exists
          ? List<String>.from(titlesSnap.data()?['titles'] ?? [])
          : <String>['King', 'Queen', 'Prince', 'Princess'];

      if (!titlesSnap.exists) {
        await FirebaseFirestore.instance
            .collection('Settings').doc(_titlesDoc)
            .set({'titles': storedTitles});
      }

      final catSnap = await FirebaseFirestore.instance
          .collection('Categories').get();

      // Sort client-side by CategoryCode (numeric-aware), matching rest of app
      final catDocs = catSnap.docs.toList()
        ..sort((a, b) {
          int n(String s) => int.tryParse(s) ?? -1;
          final aCode = (a.data().containsKey('CategoryCode')
              ? a['CategoryCode'] as String? ?? '' : '');
          final bCode = (b.data().containsKey('CategoryCode')
              ? b['CategoryCode'] as String? ?? '' : '');
          final ai = n(aCode), bi = n(bCode);
          if (ai >= 0 && bi >= 0) return ai.compareTo(bi);
          if (ai >= 0) return -1;
          if (bi >= 0) return 1;
          return aCode.compareTo(bCode);
        });

      final allCategories = catDocs.map((d) {
        final code = (d.data().containsKey('CategoryCode')
            ? d['CategoryCode'] as String? ?? '' : '');
        return {'id': d.id, 'name': d['CategoryName'] as String, 'code': code};
      }).toList();

      final futures = storedTitles.map((title) async {
        final winSnap = await FirebaseFirestore.instance
            .collection('Winners').doc(title).get();
        if (winSnap.exists) {
          final data = winSnap.data()!;
          return _TitleEntry(
            title:              title,
            winnerCategoryId:   data['CategoryId']   as String?,
            winnerCategoryName: data['CategoryName']  as String?,
            winnerName:         data['Name']          as String?,
            winnerCode:         data['Code']          as String?,
            winnerImage:        data['Image']         as String?,
          );
        }
        return _TitleEntry(title: title);
      }).toList();

      final entries = await Future.wait(futures);
      if (mounted) {
        setState(() {
          _titles        = storedTitles;
          _allCategories = allCategories;
          _entries       = entries;
          _loading       = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack('Error loading data: $e', isError: true);
    }
  }

  Future<void> _addTitle() async {
    final name = _titleCtrl.text.trim();
    if (name.isEmpty) return;
    if (_titles.map((t) => t.toLowerCase()).contains(name.toLowerCase())) {
      _snack('"$name" already exists.', isError: true);
      return;
    }
    setState(() => _addingTitle = true);
    try {
      final updated = [..._titles, name];
      await FirebaseFirestore.instance
          .collection('Settings').doc(_titlesDoc).set({'titles': updated});
      setState(() {
        _titles = updated;
        _entries.add(_TitleEntry(title: name));
        _titleCtrl.clear();
      });
      _snack('Title "$name" added.');
    } catch (e) {
      _snack('Error adding title: $e', isError: true);
    } finally {
      if (mounted) setState(() => _addingTitle = false);
    }
  }

  Future<void> _deleteTitle(String title) async {
    final updated = _titles.where((t) => t != title).toList();
    try {
      await FirebaseFirestore.instance
          .collection('Settings').doc(_titlesDoc).set({'titles': updated});
      setState(() {
        _titles = updated;
        _entries.removeWhere((e) => e.title == title);
      });
      _snack('Title "$title" removed.');
    } catch (e) {
      _snack('Error removing title: $e', isError: true);
    }
  }

  Future<void> _loadSelections(_TitleEntry entry, String categoryId) async {
    setState(() {
      entry.loadingSelections = true;
      entry.pickedName  = null;
      entry.pickedCode  = null;
      entry.pickedImage = null;
      entry.selections  = [];
    });
    try {
      final snap = await FirebaseFirestore.instance
          .collection('Categories').doc(categoryId)
          .collection('Selections').orderBy('Code').get();
      if (mounted) {
        setState(() {
          entry.selections = snap.docs.map((d) => {
            'Name':  d['Name']  as String,
            'Code':  d['Code']  as String,
            'Image': d['Image'] as String,
          }).toList();
          entry.loadingSelections = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => entry.loadingSelections = false);
    }
  }

  Future<void> _save(_TitleEntry entry) async {
    if (entry.pickedCategoryId == null || entry.pickedName == null) {
      _snack('Please select both a Category and a Winner Name.', isError: true);
      return;
    }
    setState(() => entry.saving = true);
    try {
      await FirebaseFirestore.instance.collection('Winners').doc(entry.title).set({
        'CategoryId':   entry.pickedCategoryId,
        'CategoryName': entry.pickedCategoryName,
        'Name':         entry.pickedName,
        'Code':         entry.pickedCode,
        'Image':        entry.pickedImage,
      });
      setState(() {
        entry.winnerCategoryId   = entry.pickedCategoryId;
        entry.winnerCategoryName = entry.pickedCategoryName;
        entry.winnerName         = entry.pickedName;
        entry.winnerCode         = entry.pickedCode;
        entry.winnerImage        = entry.pickedImage;
        entry.expanded           = false;
        entry.pickedCategoryId   = null;
        entry.pickedCategoryName = null;
        entry.pickedName         = null;
        entry.pickedCode         = null;
        entry.pickedImage        = null;
        entry.selections         = [];
      });
      _snack('Winner saved for title "${entry.title}"!');
    } catch (e) {
      _snack('Error saving: $e', isError: true);
    } finally {
      if (mounted) setState(() => entry.saving = false);
    }
  }

  Future<void> _delete(_TitleEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Remove Winner?',
            style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text('Remove winner for title "${entry.title}"?',
            style: GoogleFonts.inter(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: GoogleFonts.inter()),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => entry.saving = true);
    try {
      await FirebaseFirestore.instance.collection('Winners').doc(entry.title).delete();
      setState(() {
        entry.winnerCategoryId   = null;
        entry.winnerCategoryName = null;
        entry.winnerName         = null;
        entry.winnerCode         = null;
        entry.winnerImage        = null;
        entry.saving             = false;
      });
      _snack('Winner removed for title "${entry.title}".');
    } catch (e) {
      _snack('Error deleting: $e', isError: true);
      if (mounted) setState(() => entry.saving = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: isError
          ? Colors.redAccent.withValues(alpha: 0.9)
          : Colors.greenAccent.withValues(alpha: 0.9),
      content: Text(msg,
          style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _quickSetWinner(
      String catId, String catName, String name, String code) async {
    if (_titles.isEmpty) { _snack('Add a title first.', isError: true); return; }
    String? chosen;
    if (_titles.length == 1) {
      chosen = _titles.first;
    } else {
      chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => _TitlePickerDialog(titles: _titles, name: name),
      );
    }
    if (chosen == null || !mounted) return;
    try {
      await FirebaseFirestore.instance.collection('Winners').doc(chosen).set({
        'CategoryId': catId, 'CategoryName': catName,
        'Name': name, 'Code': code, 'Image': '',
      });
      final idx = _entries.indexWhere((e) => e.title == chosen);
      if (idx != -1 && mounted) {
        setState(() {
        _entries[idx].winnerCategoryId   = catId;
        _entries[idx].winnerCategoryName = catName;
        _entries[idx].winnerName         = name;
        _entries[idx].winnerCode         = code;
        _entries[idx].winnerImage        = '';
      });
      }
      _snack('"$name"' ' set as ' '$chosen!');
    } catch (e) { _snack('Error: $e', isError: true); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    return Container(
      color: _kBg,
      child: CustomScrollView(
        slivers: [
          // ── Score Board ────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _CombinedScoreBoardSection(
                categories:  _allCategories,
                isTwoRound:  _isTwoRound,
                scoringMode: _scoringMode,
                titles:      _titles,
                onQuickSetWinner: _quickSetWinner,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          // ── Manual winner form ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: _buildTitlesPanel(),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
          if (_entries.isEmpty)
            SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.emoji_events_outlined, size: 48, color: Colors.white24),
                    const SizedBox(height: 12),
                    Text('No titles configured. Add a title above.',
                        style: GoogleFonts.inter(color: Colors.white38)),
                  ]),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _buildCard(_entries[i]),
                  childCount: _entries.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTitlesPanel() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _titlesExpanded
              ? _kAccent.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.07),
          width: _titlesExpanded ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _titlesExpanded = !_titlesExpanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: _kAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.title_rounded, color: _kAccent, size: 16),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Manage Titles',
                        style: GoogleFonts.inter(
                            color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _kAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('${_titles.length}',
                        style: GoogleFonts.inter(
                            color: _kAccent, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _titlesExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: Colors.white38, size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_titlesExpanded) ...[
            const Divider(color: Colors.white12, height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_titles.isEmpty)
                    Text('No titles yet. Add one below.',
                        style: GoogleFonts.inter(color: Colors.white38, fontSize: 13))
                  else
                    Wrap(
                      spacing: 8, runSpacing: 8,
                      children: _titles.map((title) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _kAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _kAccent.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.emoji_events_rounded, color: _kAccent, size: 13),
                            const SizedBox(width: 5),
                            Text(title,
                                style: GoogleFonts.inter(
                                    color: _kAccent, fontSize: 12, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _deleteTitle(title),
                              child: const Icon(Icons.close_rounded, color: Colors.redAccent, size: 13),
                            ),
                          ],
                        ),
                      )).toList(),
                    ),
                  const SizedBox(height: 14),
                  Text('Add New Title',
                      style: GoogleFonts.inter(
                          color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF12122A),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                          ),
                          child: TextField(
                            controller: _titleCtrl,
                            style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: 'e.g. King, Queen…',
                              hintStyle: GoogleFonts.inter(color: Colors.white24, fontSize: 13),
                            ),
                            onSubmitted: (_) => _addTitle(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: _addingTitle ? null : _addTitle,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kAccent,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          child: _addingTitle
                              ? const SizedBox(
                                  width: 14, height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                              : Text('Add',
                                  style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCard(_TitleEntry entry) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: entry.expanded
              ? _kAccent.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.07),
          width: entry.expanded ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _kAccent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.emoji_events_rounded, color: _kAccent, size: 13),
                      const SizedBox(width: 5),
                      Text(entry.title,
                          style: GoogleFonts.inter(
                              color: _kAccent, fontWeight: FontWeight.w600, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _statusChip(entry.hasWinner),
                const Spacer(),
                if (entry.saving)
                  const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(color: _kAccent, strokeWidth: 2),
                  )
                else if (entry.hasWinner)
                  Row(children: [
                    _iconBtn(Icons.edit_rounded, const Color(0xFF6366F1), () {
                      setState(() {
                        entry.expanded = !entry.expanded;
                        if (entry.expanded) {
                          entry.pickedCategoryId   = entry.winnerCategoryId;
                          entry.pickedCategoryName = entry.winnerCategoryName;
                          if (entry.pickedCategoryId != null && entry.selections.isEmpty) {
                            _loadSelections(entry, entry.pickedCategoryId!);
                          }
                        }
                      });
                    }),
                    const SizedBox(width: 6),
                    _iconBtn(Icons.delete_outline_rounded, Colors.redAccent,
                        () => _delete(entry)),
                  ])
                else
                  _iconBtn(
                    entry.expanded ? Icons.keyboard_arrow_up_rounded : Icons.add_rounded,
                    _kAccent,
                    () => setState(() => entry.expanded = !entry.expanded),
                  ),
              ],
            ),
          ),

          // Collapsed winner view
          if (entry.hasWinner && !entry.expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: entry.winnerImage != null && entry.winnerImage!.isNotEmpty
                        ? Image.network(entry.winnerImage!,
                            width: 70, height: 70, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _photoPlaceholder(70))
                        : _photoPlaceholder(70),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (entry.winnerCategoryName != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(entry.winnerCategoryName!,
                                style: GoogleFonts.inter(
                                    color: Colors.white54, fontSize: 10,
                                    fontWeight: FontWeight.w600)),
                          ),
                        const SizedBox(height: 4),
                        Text(entry.winnerName ?? '—',
                            style: GoogleFonts.inter(
                                color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                        if (entry.winnerCode != null)
                          Text('Code: ${entry.winnerCode}',
                              style: GoogleFonts.inter(color: Colors.white38, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Expanded form
          if (entry.expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 14),

                  _fieldLabel('Step 1 — Select Category'),
                  const SizedBox(height: 6),
                  _allCategories.isEmpty
                      ? _emptyHint('No categories found')
                      : _categoryDropdown(entry),

                  const SizedBox(height: 14),

                  _fieldLabel('Step 2 — Select Winner Name'),
                  const SizedBox(height: 6),
                  if (entry.pickedCategoryId == null)
                    _emptyHint('Select a category first')
                  else if (entry.loadingSelections)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(child: CircularProgressIndicator(color: _kAccent)),
                    )
                  else if (entry.selections.isEmpty)
                    _emptyHint('No selections in this category')
                  else
                    _dropdown<String>(
                      value: entry.pickedName,
                      hint: 'Select Winner Name',
                      items: entry.selections.map((s) => s['Name']!).toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        final sel = entry.selections.firstWhere((s) => s['Name'] == v);
                        setState(() {
                          entry.pickedName  = v;
                          entry.pickedCode  = sel['Code'];
                          entry.pickedImage = sel['Image'];
                        });
                      },
                    ),

                  // Preview
                  if (entry.pickedName != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _kAccent.withValues(alpha: 0.2)),
                      ),
                      child: Row(children: [
                        if (entry.pickedImage != null && entry.pickedImage!.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(entry.pickedImage!,
                                width: 60, height: 60, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _photoPlaceholder(60)),
                          )
                        else
                          _photoPlaceholder(60),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _kAccent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(entry.title,
                                    style: GoogleFonts.inter(
                                        color: _kAccent, fontSize: 10,
                                        fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                              ),
                              const SizedBox(height: 3),
                              if (entry.pickedCategoryName != null)
                                Text(entry.pickedCategoryName!,
                                    style: GoogleFonts.inter(
                                        color: Colors.white54, fontSize: 11)),
                              Text(entry.pickedName ?? '',
                                  style: GoogleFonts.inter(
                                      color: Colors.white, fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                              if (entry.pickedCode != null)
                                Text('Code: ${entry.pickedCode}',
                                    style: GoogleFonts.inter(
                                        color: Colors.white38, fontSize: 11)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ],

                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: entry.saving ? null : () => _save(entry),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kAccent,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        icon: entry.saving
                            ? const SizedBox(
                                width: 14, height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black))
                            : const Icon(Icons.save_rounded, size: 16),
                        label: Text(entry.saving ? 'Saving...' : 'Save Winner',
                            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        entry.expanded           = false;
                        entry.pickedCategoryId   = null;
                        entry.pickedCategoryName = null;
                        entry.pickedName         = null;
                        entry.pickedCode         = null;
                        entry.pickedImage        = null;
                        entry.selections         = [];
                      }),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white54,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(
                            vertical: 13, horizontal: 14),
                      ),
                      child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13)),
                    ),
                  ]),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoryDropdown(_TitleEntry entry) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF12122A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: entry.pickedCategoryId,
            hint: Text('Select Category',
                style: GoogleFonts.inter(color: Colors.white38, fontSize: 13)),
            isExpanded: true,
            dropdownColor: const Color(0xFF1A1A35),
            iconEnabledColor: Colors.white38,
            style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
            items: _allCategories.map((cat) {
                      final code = cat['code'] ?? '';
                      final label = code.isNotEmpty
                          ? '$code — ${cat['name']!}'
                          : cat['name']!;
                      return DropdownMenuItem<String>(
                        value: cat['id'],
                        child: Text(label),
                      );
                    }).toList(),
            onChanged: (id) {
              if (id == null) return;
              final cat = _allCategories.firstWhere((c) => c['id'] == id);
              setState(() {
                entry.pickedCategoryId   = id;
                entry.pickedCategoryName = cat['name'];
              });
              _loadSelections(entry, id);
            },
          ),
        ),
      );

  Widget _statusChip(bool hasWinner) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: hasWinner
              ? Colors.green.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 6, height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasWinner ? Colors.greenAccent : Colors.white24,
            ),
          ),
          const SizedBox(width: 5),
          Text(hasWinner ? 'Set' : 'Empty',
              style: GoogleFonts.inter(
                  fontSize: 11,
                  color: hasWinner ? Colors.greenAccent : Colors.white38)),
        ]),
      );

  Widget _iconBtn(IconData icon, Color color, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
      );

  Widget _fieldLabel(String text) => Text(text,
      style: GoogleFonts.inter(
          color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600));

  Widget _emptyHint(String text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: GoogleFonts.inter(color: Colors.white38, fontSize: 13)),
      );

  Widget _photoPlaceholder(double size) => Container(
        width: size, height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF12122A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(Icons.person_outline_rounded,
            color: Colors.white24, size: size * 0.4),
      );

  Widget _dropdown<T>({
    required T? value,
    required String hint,
    required List<String> items,
    required ValueChanged<T?> onChanged,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF12122A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            hint: Text(hint,
                style: GoogleFonts.inter(color: Colors.white38, fontSize: 13)),
            isExpanded: true,
            dropdownColor: const Color(0xFF1A1A35),
            iconEnabledColor: Colors.white38,
            style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
            items: items
                .map((item) =>
                    DropdownMenuItem<T>(value: item as T, child: Text(item)))
                .toList(),
            onChanged: onChanged,
          ),
        ),
      );
}

// ── Title picker dialog ───────────────────────────────────────────────────────
class _TitlePickerDialog extends StatefulWidget {
  final List<String> titles;
  final String name;
  const _TitlePickerDialog({required this.titles, required this.name});
  @override
  State<_TitlePickerDialog> createState() => _TitlePickerDialogState();
}

class _TitlePickerDialogState extends State<_TitlePickerDialog> {
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  String? _selected;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _kCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Set "${widget.name}" as...',
          style: GoogleFonts.inter(
              color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
      content: RadioGroup<String>(
        groupValue: _selected,
        onChanged: (v) => setState(() => _selected = v),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.titles
              .map(
                (t) => RadioListTile<String>(
                  value: t,
                  title: Text(
                    t,
                    style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
                  ),
                  activeColor: _kAccent,
                ),
              )
              .toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: GoogleFonts.inter(color: Colors.white54)),
        ),
        FilledButton(
          onPressed: _selected == null ? null : () => Navigator.pop(context, _selected),
          style: FilledButton.styleFrom(backgroundColor: _kAccent),
          child: Text('Confirm',
              style: GoogleFonts.inter(color: Colors.black, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ── Combined Score Board (R1 + R2 + Judge Avg + Total) ───────────────────────
//  • one_round          → shows R1 votes only  (getR1CategoryScores)
//  • two_round + judges → shows R1 | Judge Avg | Total  (getCombinedCategoryScores)
//  • two_round + both   → shows R1 | R2 Votes | Judge Avg | Total
// ─────────────────────────────────────────────────────────────────────────────
class _CombinedScoreBoardSection extends StatefulWidget {
  final List<Map<String, String>> categories;
  final bool   isTwoRound;
  final String scoringMode; // 'judges_only' | 'both'
  final List<String> titles;
  final Future<void> Function(String, String, String, String) onQuickSetWinner;

  const _CombinedScoreBoardSection({
    required this.categories,
    required this.isTwoRound,
    required this.scoringMode,
    required this.titles,
    required this.onQuickSetWinner,
  });

  @override
  State<_CombinedScoreBoardSection> createState() =>
      _CombinedScoreBoardSectionState();
}

class _CombinedScoreBoardSectionState
    extends State<_CombinedScoreBoardSection> {
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _rankColors = [
    Color(0xFFFFCA28), Color(0xFFB0BEC5), Color(0xFF8D6E63),
  ];

  bool _expanded  = true;
  int  _refreshKey = 0;
  final Map<String, Future<List<Map<String, dynamic>>>> _futures = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void didUpdateWidget(_CombinedScoreBoardSection old) {
    super.didUpdateWidget(old);
    // Reload when mode changes
    if (old.isTwoRound != widget.isTwoRound ||
        old.scoringMode != widget.scoringMode) {
      _refreshKey++;
      _loadAll();
    }
  }

  void _loadAll() {
    _futures.clear();
    for (final cat in widget.categories) {
      _futures[cat['id']!] = widget.isTwoRound
          ? DatabaseMethods().getCombinedCategoryScores(cat['id']!)
          : DatabaseMethods().getR1CategoryScores(cat['id']!);
    }
  }

  void _refresh() => setState(() { _refreshKey++; _loadAll(); });

  @override
  Widget build(BuildContext context) {
    final bool showR2Votes =
        widget.isTwoRound && widget.scoringMode == 'both';

    // Header label
    String headerTitle;
    String headerSub;
    if (!widget.isTwoRound) {
      headerTitle = 'Round 1 Score Board';
      headerSub   = 'Ranked by public vote count';
    } else if (showR2Votes) {
      headerTitle = 'Combined Score Board';
      headerSub   = 'R1 Votes + R2 Votes + Judge Avg = Total';
    } else {
      headerTitle = 'Combined Score Board';
      headerSub   = 'R1 Votes + Judge Avg = Total';
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _expanded
              ? _kAccent.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.07),
          width: _expanded ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.leaderboard_rounded,
                      color: _kAccent, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headerTitle,
                          style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                      Text(headerSub,
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded,
                      color: Colors.white54, size: 18),
                  onPressed: _refresh,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 8),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: Colors.white38, size: 20,
                ),
              ]),
            ),
          ),

          if (_expanded) ...[
            const Divider(color: Colors.white12, height: 1),
            if (widget.categories.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('No categories found.',
                    style: GoogleFonts.inter(
                        color: Colors.white38, fontSize: 13)),
              )
            else
              ...widget.categories.map((cat) => _CombinedCatCard(
                    key: ValueKey('${cat['id']}_$_refreshKey'),
                    categoryId:   cat['id']!,
                    categoryName: cat['name']!,
                    categoryCode: cat['code'] ?? '',
                    isTwoRound:   widget.isTwoRound,
                    showR2Votes:  showR2Votes,
                    scoresFuture: _futures[cat['id']!]!,
                    rankColors:   _rankColors,
                    accent:       _kAccent,
                    titles:       widget.titles,
                    onQuickSetWinner: widget.onQuickSetWinner,
                  )),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

// ── Per-category combined score card ─────────────────────────────────────────
class _CombinedCatCard extends StatelessWidget {
  final String categoryId, categoryName, categoryCode;
  final bool   isTwoRound, showR2Votes;
  final Future<List<Map<String, dynamic>>> scoresFuture;
  final List<Color> rankColors;
  final Color accent;
  final List<String> titles;
  final Future<void> Function(String, String, String, String) onQuickSetWinner;

  static const _r1Color     = Color(0xFF6366F1);  // indigo  – R1 votes
  static const _r2Color     = Color(0xFF3B82F6);  // blue    – R2 votes
  static const _judgeColor  = Color(0xFFEC4899);  // pink    – judge avg
  static const _totalColor  = Color(0xFFFFCA28);  // gold    – total

  const _CombinedCatCard({
    super.key,
    required this.categoryId,
    required this.categoryName,
    required this.categoryCode,
    required this.isTwoRound,
    required this.showR2Votes,
    required this.scoresFuture,
    required this.rankColors,
    required this.accent,
    required this.titles,
    required this.onQuickSetWinner,
  });

  @override
  Widget build(BuildContext context) {
    final label = categoryCode.isNotEmpty
        ? '$categoryCode — $categoryName'
        : categoryName;

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: scoresFuture,
      builder: (_, snap) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Category header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: accent.withValues(alpha: 0.3)),
                  ),
                  child: Text(label,
                      style: GoogleFonts.inter(
                          color: accent, fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
                if (snap.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(width: 10),
                  const SizedBox(
                    width: 12, height: 12,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Color(0xFFF59E0B)),
                  ),
                ],
              ]),
            ),

            if (snap.hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text('Error: ${snap.error}',
                    style: GoogleFonts.inter(
                        color: Colors.redAccent, fontSize: 12)),
              )
            else if (!snap.hasData ||
                snap.connectionState == ConnectionState.waiting)
              const SizedBox.shrink()
            else if (snap.data!.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  isTwoRound
                      ? 'No results yet — scores not submitted.'
                      : 'No selections found.',
                  style: GoogleFonts.inter(
                      color: Colors.white38, fontSize: 12)),
              )
            else
              ...snap.data!.asMap().entries.map((entry) {
                final i    = entry.key;
                final item = entry.value;

                // ── One-round: only R1 votes ─────────────────────────────
                if (!isTwoRound) {
                  final name  = item['name']  as String;
                  final code  = item['code']  as String;
                  final votes = item['votes'] as int;
                  final maxV  = (snap.data!.first['votes'] as int? ?? 1);
                  final ratio = maxV > 0 ? (votes / maxV).clamp(0.0, 1.0) : 0.0;
                  final rColor= i < 3 ? rankColors[i] : Colors.white24;
                  final isTop = i == 0;

                  return _scoreRow(
                    context: context,
                    i: i, rankColor: rColor, isTop: isTop,
                    name: name, code: code,
                    ratio: ratio,
                    barColor: _r1Color,
                    chips: [_chip('R1', '$votes votes', _r1Color)],
                    onSetWinner: isTop && titles.isNotEmpty
                        ? () => onQuickSetWinner(categoryId, categoryName, name, code)
                        : null,
                  );
                }

                // ── Two-round: combined scores ───────────────────────────
                final name   = item['selectionName'] as String;
                final code   = item['selectionCode'] as String;
                final r1     = item['r1Votes']    as int;
                final r2     = item['r2Votes']    as int;
                final jAvg   = item['judgeAvg']   as double;
                final total  = item['totalScore'] as double;
                final maxT   = (snap.data!.first['totalScore'] as double? ?? 1.0);
                final ratio  = maxT > 0 ? (total / maxT).clamp(0.0, 1.0) : 0.0;
                final rColor = i < 3 ? rankColors[i] : Colors.white24;
                final isTop  = i == 0;

                final chips = <Widget>[
                  _chip('R1', '$r1 votes', _r1Color),
                  if (showR2Votes) _chip('R2 Voters', '$r2 votes', _r2Color),
                  _chip('Judge Avg', jAvg.toStringAsFixed(1), _judgeColor),
                  _chip('Total', total.toStringAsFixed(1), _totalColor),
                ];

                return _scoreRow(
                  context: context,
                  i: i, rankColor: rColor, isTop: isTop,
                  name: name, code: code,
                  ratio: ratio,
                  barColor: isTop ? _totalColor : _r1Color,
                  chips: chips,
                  onSetWinner: isTop && titles.isNotEmpty
                      ? () => onQuickSetWinner(categoryId, categoryName, name, code)
                      : null,
                );
              }),

            const Divider(color: Colors.white12, height: 1),
          ],
        );
      },
    );
  }

  Widget _scoreRow({
    required BuildContext context,
    required int i,
    required Color rankColor,
    required bool isTop,
    required String name,
    required String code,
    required double ratio,
    required Color barColor,
    required List<Widget> chips,
    required VoidCallback? onSetWinner,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isTop
            ? const Color(0xFFFFCA28).withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isTop
              ? const Color(0xFFFFCA28).withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.05),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Name row
        Row(children: [
          // Rank badge
          Container(
            width: 26, height: 26,
            decoration: BoxDecoration(
              color: rankColor.withValues(alpha: i < 3 ? 0.2 : 0.06),
              shape: BoxShape.circle,
              border: Border.all(color: rankColor, width: 1.5),
            ),
            child: Center(
              child: i == 0
                  ? const Icon(Icons.emoji_events_rounded,
                      size: 13, color: Color(0xFFFFCA28))
                  : Text('${i + 1}',
                      style: TextStyle(
                          color: rankColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 10)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              code.isNotEmpty ? '$code  $name' : name,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: isTop ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Set Winner button
          if (onSetWinner != null)
            GestureDetector(
              onTap: onSetWinner,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: Colors.greenAccent.withValues(alpha: 0.3)),
                ),
                child: Text('Set Winner',
                    style: GoogleFonts.inter(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.w700,
                        fontSize: 11)),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        // Score chips
        Wrap(spacing: 6, runSpacing: 4, children: chips),
        const SizedBox(height: 8),
        // Progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            backgroundColor: Colors.white.withValues(alpha: 0.05),
            valueColor: AlwaysStoppedAnimation(barColor),
          ),
        ),
      ]),
    );
  }

  Widget _chip(String label, String value, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: RichText(
          text: TextSpan(
            style: GoogleFonts.inter(fontSize: 11),
            children: [
              TextSpan(
                  text: '$label: ',
                  style: TextStyle(color: color.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w500)),
              TextSpan(
                  text: value,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );
}
