import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Finalist Manager
// Admin picks Top N finalists per category (auto-pulled from R1 votes).
// Once locked, finalists are visible to the public and judges can score them.
// ─────────────────────────────────────────────────────────────────────────────

class FinalistManager extends StatefulWidget {
  const FinalistManager({super.key});
  @override
  State<FinalistManager> createState() => _FinalistManagerState();
}

class _FinalistManagerState extends State<FinalistManager> {
  static const _kBg = Color(0xFF0D0D1A);
  static const _kCard = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _kGreen = Color(0xFF10B981);
  static const _kViolet = Color(0xFF8B5CF6);

  // ── State ─────────────────────────────────────────────────────────────────
  bool _loading = true;
  int _topN = 5;
  bool _round1Closed = false; // auto-pull only allowed when Round 1 is closed

  // categoryId -> list of finalist maps {id, name, selectionCode, r1VoteCount}
  final Map<String, List<Map<String, dynamic>>> _finalists = {};
  // categoryId -> isLocked
  final Map<String, bool> _locked = {};
  // categoryId -> {id, name, code}
  List<Map<String, String>> _categories = [];
  // tracking per-category loading/saving
  final Set<String> _pulling = {};
  final Set<String> _locking = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() => _loading = true);

    // Load EventConfig for TopN and Round 1 status
    final cfg = await DatabaseMethods().getEventConfig();
    if (!mounted) return;
    _topN = (cfg['round1TopN'] ?? 5) as int;
    _round1Closed = (cfg['round1Status'] ?? 'open') == 'closed';

    // Load categories (sorted numerically by CategoryCode)
    final catSnap =
        await FirebaseFirestore.instance.collection('Categories').get();
    if (!mounted) return;

    // Pad numeric parts so string-compare gives correct order:
    // 'CO1' -> 'CO000001', 'CO10' -> 'CO000010', '2' -> '000002'
    String catKey(String s) =>
        s.replaceAllMapped(RegExp(r'\d+'), (m) => m.group(0)!.padLeft(6, '0'));

    final sorted = catSnap.docs.toList()
      ..sort((a, b) {
        final aCode = (a.data().containsKey('CategoryCode')
            ? a['CategoryCode'] as String? ?? ''
            : '');
        final bCode = (b.data().containsKey('CategoryCode')
            ? b['CategoryCode'] as String? ?? ''
            : '');
        return catKey(aCode).compareTo(catKey(bCode));
      });

    final cats = sorted
        .map((d) => {
              'id': d.id,
              'name': (d.data()['CategoryName'] ?? '') as String,
              'code': (d.data().containsKey('CategoryCode')
                  ? d['CategoryCode'] as String? ?? ''
                  : ''),
            })
        .toList();

    // Load existing finalists from Firestore
    final Map<String, List<Map<String, dynamic>>> finalistsMap = {};
    final Map<String, bool> lockedMap = {};

    for (final cat in cats) {
      final data = await DatabaseMethods().getFinalists(cat['id']!);
      if (!mounted) return;
      if (data != null) {
        finalistsMap[cat['id']!] = (data['selections'] as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        lockedMap[cat['id']!] = data['isLocked'] as bool? ?? false;
      } else {
        finalistsMap[cat['id']!] = [];
        lockedMap[cat['id']!] = false;
      }
    }

    if (!mounted) return;
    setState(() {
      _categories = cats;
      // Clear stale data before repopulating (fixes refresh bug)
      _finalists
        ..clear()
        ..addAll(finalistsMap);
      _locked
        ..clear()
        ..addAll(lockedMap);
      _round1Closed = (cfg['round1Status'] ?? 'open') == 'closed';
      _loading = false;
    });
  }

  Future<void> _autoPull(String categoryId) async {
    setState(() => _pulling.add(categoryId));
    try {
      final list =
          await DatabaseMethods().computeTopNFinalists(categoryId, _topN);
      if (list.isEmpty) {
        // No selections with votes — nothing to store
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No Round 1 votes found for this category.',
                style: GoogleFonts.inter(color: Colors.white)),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ));
        }
        return;
      }
      await DatabaseMethods().saveFinalists(categoryId, list);
      if (!mounted) return;
      setState(() {
        _finalists[categoryId] = list;
        _locked[categoryId] = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to pull finalists: $e',
              style: GoogleFonts.inter(color: Colors.white)),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } finally {
      if (mounted) setState(() => _pulling.remove(categoryId));
    }
  }

  Future<void> _lock(String categoryId) async {
    if (!mounted) return;
    setState(() => _locking.add(categoryId));
    try {
      await DatabaseMethods().lockFinalists(categoryId);

      // Auto-close non-finalist selections (isActive: false)
      final finalistIds = (_finalists[categoryId] ?? [])
          .map((s) => s['id'] as String)
          .toList();
      await DatabaseMethods().closeNonFinalistSelections(categoryId, finalistIds);

      if (!mounted) return;
      setState(() {
        _locked[categoryId] = true;
        _locking.remove(categoryId);
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Finalists locked & published! Non-finalists closed.',
            style: GoogleFonts.inter(color: Colors.white)),
        backgroundColor: _kGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (mounted) {
        setState(() => _locking.remove(categoryId));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to lock: $e',
              style: GoogleFonts.inter(color: Colors.white)),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    }
  }

  void _removeFinalist(String categoryId, int index) {
    if (_locked[categoryId] == true) return;
    final updated = List<Map<String, dynamic>>.from(_finalists[categoryId]!);
    updated.removeAt(index);
    setState(() => _finalists[categoryId] = updated);
    DatabaseMethods().saveFinalists(categoryId, updated);
  }

  void _reorder(String categoryId, int oldIndex, int newIndex) {
    if (_locked[categoryId] == true) return;
    final updated = List<Map<String, dynamic>>.from(_finalists[categoryId]!);
    if (newIndex > oldIndex) newIndex--;
    updated.insert(newIndex, updated.removeAt(oldIndex));
    setState(() => _finalists[categoryId] = updated);
    DatabaseMethods().saveFinalists(categoryId, updated);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    return Container(
      color: _kBg,
      child: Column(children: [
        _header(),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            itemCount: _categories.length,
            itemBuilder: (_, i) => _categoryCard(_categories[i]),
          ),
        ),
      ]),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _header() => Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: _kViolet.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.people_alt_rounded,
                    color: _kViolet, size: 22)),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Finalist Manager',
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                  Text(
                      'Top $_topN per category. Pull from Round 1 votes, then lock.',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 12)),
                ])),
            OutlinedButton.icon(
              onPressed: _loading ? null : _loadAll,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text('Refresh', style: GoogleFonts.inter(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white54,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ]),
          // Warning banner — shown when Round 1 is still open
          if (!_round1Closed) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _kAccent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kAccent.withValues(alpha: 0.35)),
              ),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded,
                    color: _kAccent, size: 16),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                  'Round 1 voting is still open. Close Round 1 in Event Setup before pulling finalists.',
                  style: GoogleFonts.inter(color: _kAccent, fontSize: 12),
                )),
              ]),
            ),
          ],
          const SizedBox(height: 16),
        ]),
      );

  // ── Category card ─────────────────────────────────────────────────────────

  Widget _categoryCard(Map<String, String> cat) {
    final catId = cat['id']!;
    final list = _finalists[catId] ?? [];
    final isLocked = _locked[catId] == true;
    final isPulling = _pulling.contains(catId);
    final isLocking = _locking.contains(catId);

    // Pick a deterministic colour per category code
    const palette = [
      Color(0xFF6366F1),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFFEC4899),
      Color(0xFF3B82F6),
      Color(0xFF8B5CF6),
      Color(0xFFEF4444),
      Color(0xFF14B8A6),
    ];
    final code = cat['code'] ?? '';
    final cIdx = (int.tryParse(code) ?? 0) % palette.length;
    final color = palette[cIdx];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isLocked
                ? _kGreen.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Card header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Row(children: [
            // Code badge
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Center(
                  child: Text(code.isNotEmpty ? code : '?',
                      style: GoogleFonts.inter(
                          color: color,
                          fontSize: 13,
                          fontWeight: FontWeight.w800))),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(cat['name']!,
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  Text('${list.length} / $_topN finalists',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 11)),
                ])),

            // Lock badge
            if (isLocked)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _kGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kGreen.withValues(alpha: 0.4)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_rounded, color: _kGreen, size: 11),
                  const SizedBox(width: 4),
                  Text('Locked',
                      style: GoogleFonts.inter(
                          color: _kGreen,
                          fontSize: 10,
                          fontWeight: FontWeight.w700)),
                ]),
              ),

            // Auto-pull button
            if (!isLocked)
              isPulling
                  ? const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _kAccent))
                  : Tooltip(
                      message: _round1Closed
                          ? 'Auto-select Top $_topN from Round 1 votes'
                          : 'Close Round 1 voting first',
                      child: IconButton(
                        icon: const Icon(Icons.download_rounded, size: 18),
                        color: _round1Closed ? _kAccent : Colors.white24,
                        onPressed:
                            _round1Closed ? () => _autoPull(catId) : null,
                      )),

            // Lock button
            if (!isLocked && list.isNotEmpty)
              isLocking
                  ? const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _kGreen))
                  : Tooltip(
                      message: 'Lock & publish finalists',
                      child: IconButton(
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        color: _kGreen,
                        onPressed: () => _confirmLock(catId, cat['name']!),
                      )),
          ]),
        ),

        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Center(
                  child: Column(children: [
                const Icon(Icons.download_rounded,
                    color: Colors.white24, size: 28),
                const SizedBox(height: 8),
                Text('No finalists yet. Tap ↓ to auto-pull top $_topN.',
                    style:
                        GoogleFonts.inter(color: Colors.white24, fontSize: 12)),
              ])),
            ),
          )
        else
          // Reorderable finalist list
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: isLocked
                ? Column(
                    children: list
                        .asMap()
                        .entries
                        .map((e) => _finalistTile(e.key, e.value, color, catId,
                            locked: true))
                        .toList())
                : ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    onReorderItem: (oldIndex, newIndex) =>
                        _reorder(catId, oldIndex, newIndex),
                    children: list
                        .asMap()
                        .entries
                        .map((e) => _finalistTile(e.key, e.value, color, catId,
                            key:
                                ValueKey('${catId}_${e.value['id']}_${e.key}')))
                        .toList(),
                  ),
          ),
      ]),
    );
  }

  Widget _finalistTile(
    int rank,
    Map<String, dynamic> sel,
    Color color,
    String catId, {
    bool locked = false,
    Key? key,
  }) {
    final name = sel['name'] as String? ?? '—';
    final code = sel['selectionCode'] as String? ?? '';
    final votes = sel['r1VoteCount'] ?? 0;
    final rankNum = rank + 1;

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(children: [
        // Rank badge
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: rankNum <= 3
                ? color.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Center(
              child: Text('$rankNum',
                  style: GoogleFonts.inter(
                      color: rankNum <= 3 ? color : Colors.white38,
                      fontSize: 12,
                      fontWeight: FontWeight.w800))),
        ),
        const SizedBox(width: 10),

        // Name + code
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          if (code.isNotEmpty)
            Text(code,
                style: GoogleFonts.inter(color: Colors.white38, fontSize: 10)),
        ])),

        // Vote count chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.how_to_vote_rounded,
                color: Colors.white24, size: 11),
            const SizedBox(width: 4),
            Text('$votes',
                style: GoogleFonts.inter(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ]),
        ),

        // Remove button (only if not locked)
        if (!locked) ...[
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => _removeFinalist(catId, rank),
            child: const Icon(Icons.close_rounded,
                color: Colors.white24, size: 16),
          ),
          const SizedBox(width: 4),
          // Drag handle
          const Icon(Icons.drag_handle_rounded,
              color: Colors.white24, size: 18),
        ],
      ]),
    );
  }

  Future<void> _confirmLock(String catId, String catName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Lock Finalists',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_rounded, color: _kGreen, size: 40),
          const SizedBox(height: 12),
          Text('Lock finalists for "$catName"?',
              style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
              'This will make the finalist list visible to the public. '
              'You cannot reorder or remove finalists after locking.',
              style: GoogleFonts.inter(color: Colors.white38, fontSize: 12),
              textAlign: TextAlign.center),
        ]),
        actions: [
          TextButton(
              // Use dialog context (ctx) to close only the dialog
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Lock & Publish',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok == true) _lock(catId);
  }
}
