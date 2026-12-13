import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/services/sync_service.dart';

class VotedList extends StatefulWidget {
  const VotedList({super.key});

  @override
  State<VotedList> createState() => _VotedListState();
}

class _VotedListState extends State<VotedList> {
  // Combined Round 1 + Round 2 items (each has a 'Round' field: 1 or 2)
  List<Map<String, dynamic>> votedItems = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ── Sort helper ──────────────────────────────────────────────────────────────

  /// Sorts in-place: primarily by CategoryCode, secondarily by Round (1 before 2).
  void _sort(List<Map<String, dynamic>> list) {
    list.sort((a, b) {
      final codeA  = (a['CategoryCode'] as String? ?? '').toLowerCase();
      final codeB  = (b['CategoryCode'] as String? ?? '').toLowerCase();
      final cmp    = codeA.compareTo(codeB);
      if (cmp != 0) return cmp;
      final roundA = (a['Round'] as int?) ?? 1;
      final roundB = (b['Round'] as int?) ?? 1;
      return roundA.compareTo(roundB);
    });
  }

  /// CategoryId → CategoryCode lookup from local cache.
  Future<Map<String, String>> _loadCategoryCodeMap() async {
    try {
      final prefs    = await SharedPreferences.getInstance();
      final catsJson = prefs.getString(SyncService.keyCategories);
      if (catsJson == null) return {};
      final cats = (jsonDecode(catsJson) as List<dynamic>)
          .cast<Map<String, dynamic>>();
      return {
        for (final c in cats)
          (c['Id'] as String? ?? ''): (c['Code'] as String? ?? ''),
      };
    } catch (_) {
      return {};
    }
  }

  // ── Load ─────────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);

    // Load current user ID once — used to filter all sources
    final userId = await SharedPreferenceHelper().getUserId();

    final List<Map<String, dynamic>> combined = [];

    // ── Round 1: local cache first ────────────────────────────────────────────
    final r1Cached = await SyncService.getLocalVotedList();
    // Filter by userId so users on a shared device only see their own votes
    final r1Mine = userId != null
        ? r1Cached.where((e) => e['UserId'] == userId).toList()
        : r1Cached;

    if (r1Mine.isNotEmpty) {
      for (final e in r1Mine) {
        combined.add({...e, 'Round': e['Round'] ?? 1});
      }
    } else if (userId != null) {
      // Fallback to Firestore
      final codeMap = await _loadCategoryCodeMap();
      final snapshot = await DatabaseMethods().fetchVotedList(userId).first;
      for (final doc in snapshot.docs) {
        final vote   = doc.data();
        final catCode = codeMap[vote['CategoryId'] as String? ?? ''] ?? '';
        try {
          final details = await DatabaseMethods()
              .getSelectionDetail(vote['CategoryId'], vote['SelectionId']);
          combined.add({
            ...vote,
            'UserId':         userId,
            'CategoryCode':   catCode,
            'SelectionName':  details['Name']  ?? 'Unknown',
            'SelectionImage': details['Image'] ?? '',
            'SelectionCode':  details['Code']  ?? '—',
            'Round':          vote['Round']    ?? 1,
          });
        } catch (_) {
          combined.add({
            ...vote,
            'UserId':         userId,
            'CategoryCode':   catCode,
            'SelectionName':  'Unknown',
            'SelectionImage': '',
            'SelectionCode':  '—',
            'Round':          vote['Round'] ?? 1,
          });
        }
      }
    }

    // ── Round 2: local cache first ────────────────────────────────────────────
    final r2Cached = await SyncService.getLocalRound2VotedList();
    final r2Mine   = userId != null
        ? r2Cached.where((e) => e['UserId'] == userId).toList()
        : r2Cached;

    if (r2Mine.isNotEmpty) {
      for (final e in r2Mine) {
        combined.add({...e, 'Round': 2});
      }
    } else if (userId != null) {
      // Fallback to Firestore
      final codeMap = await _loadCategoryCodeMap();
      final snapshot =
          await DatabaseMethods().fetchRound2VotedListOnce(userId);
      for (final doc in snapshot.docs) {
        final vote    = doc.data();
        final catCode = codeMap[vote['CategoryId'] as String? ?? ''] ?? '';
        try {
          final details = await DatabaseMethods()
              .getSelectionDetail(vote['CategoryId'], vote['SelectionId']);
          combined.add({
            ...vote,
            'UserId':         userId,
            'CategoryCode':   catCode,
            'SelectionName':  details['Name']  ?? 'Unknown',
            'SelectionImage': details['Image'] ?? '',
            'SelectionCode':  details['Code']  ?? '—',
            'Round':          2,
          });
        } catch (_) {
          combined.add({
            ...vote,
            'UserId':         userId,
            'CategoryCode':   catCode,
            'SelectionName':  'Unknown',
            'SelectionImage': '',
            'SelectionCode':  '—',
            'Round':          2,
          });
        }
      }
    }

    _sort(combined);
    if (mounted) setState(() { votedItems = combined; _loading = false; });
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Widget _avatar(String imageUrl, {double radius = 28}) {
    final cs = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primary.withValues(alpha: 0.1),
      child: ClipOval(
        child: imageUrl.isNotEmpty
            ? Image.network(
                imageUrl,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallbackAvatar(radius),
              )
            : _fallbackAvatar(radius),
      ),
    );
  }

  Widget _fallbackAvatar(double radius) => Image.asset(
        'images/avatar.png',
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
      );

  String _formatDate(dynamic ts) {
    try {
      final dt = ts is String ? DateTime.parse(ts) : ts.toDate() as DateTime;
      return DateFormat('dd MMM yyyy  •  hh:mm a').format(dt);
    } catch (_) {
      return '—';
    }
  }

  // ── Chips ────────────────────────────────────────────────────────────────────

  Widget _goldChip(String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFFCA28).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: const Color(0xFFFFCA28).withValues(alpha: 0.5)),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Color(0xFFF9A825),
                fontWeight: FontWeight.w600,
                fontSize: 11)),
      );

  /// Round badge — green for Round 1, purple for Round 2.
  Widget _roundBadge(int round) {
    final color  = round == 2 ? const Color(0xFF8B5CF6) : const Color(0xFF10B981);
    final label  = 'Round $round';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(label,
          style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 10,
              letterSpacing: 0.3)),
    );
  }

  // ── Detail bottom-sheet ───────────────────────────────────────────────────────

  void _showDetails(Map<String, dynamic> vote) {
    final round = (vote['Round'] as int?) ?? 1;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs  = Theme.of(ctx).colorScheme;
        final isDk = Theme.of(ctx).brightness == Brightness.dark;
        final bg   = isDk ? const Color(0xFF102040) : Colors.white;

        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, MediaQuery.of(ctx).viewInsets.bottom + 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),

              // Avatar
              CircleAvatar(
                radius: 44,
                backgroundColor: cs.primary.withValues(alpha: 0.1),
                child: ClipOval(
                  child: (vote['SelectionImage'] ?? '').isNotEmpty
                      ? Image.network(
                          vote['SelectionImage']!,
                          width: 88, height: 88, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Image.asset(
                              'images/avatar.png',
                              width: 88, height: 88, fit: BoxFit.cover),
                        )
                      : Image.asset('images/avatar.png',
                          width: 88, height: 88, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 14),

              // Name
              Text(
                vote['SelectionName'] ?? '—',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // Code chip + Round badge row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _goldChip(vote['SelectionCode'] ?? '—'),
                  const SizedBox(width: 8),
                  _roundBadge(round),
                ],
              ),
              const SizedBox(height: 24),
              Divider(color: cs.outline.withValues(alpha: 0.2)),
              const SizedBox(height: 16),

              // Info rows
              _detailRow(Icons.category_outlined, 'Category',
                  vote['CategoryName'] ?? '—', cs),
              const SizedBox(height: 12),
              _detailRow(Icons.how_to_vote_rounded, 'Round',
                  'Round $round', cs),
              const SizedBox(height: 12),
              _detailRow(Icons.access_time_rounded, 'Voted At',
                  _formatDate(vote['VotedAt']), cs),
              const SizedBox(height: 12),
              _detailRow(Icons.vpn_key_outlined, 'Secret Code',
                  vote['SecretCode'] ?? '—', cs),
              const SizedBox(height: 28),

              // Close button
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Close',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _detailRow(
      IconData icon, String label, String value, ColorScheme cs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withValues(alpha: 0.5),
                      letterSpacing: 0.5)),
              const SizedBox(height: 2),
              Text(value,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface)),
            ],
          ),
        ),
      ],
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs   = Theme.of(context).colorScheme;
    final isDk = _isDark;

    return Scaffold(
      backgroundColor: cs.surface,

      // ── AppBar ──────────────────────────────────────────────────────────────
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(color: cs.primary),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: const Text(
          'Your Voted List',
          style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        ),
      ),

      // ── Body ────────────────────────────────────────────────────────────────
      body: _loading
          ? Center(child: CircularProgressIndicator(color: cs.primary))
          : votedItems.isEmpty
              ? _emptyState(cs)
              : RefreshIndicator(
                  onRefresh: _load,
                  color: cs.secondary,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    itemCount: votedItems.length,
                    itemBuilder: (_, i) =>
                        _buildCard(votedItems[i], cs, isDk),
                  ),
                ),
    );
  }

  // ── Empty state ──────────────────────────────────────────────────────────────

  Widget _emptyState(ColorScheme cs) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 90, height: 90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.08),
            ),
            child: Icon(Icons.how_to_vote_outlined,
                size: 42, color: cs.primary.withValues(alpha: 0.5)),
          ),
          const SizedBox(height: 20),
          Text('No votes yet',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface)),
          const SizedBox(height: 6),
          Text('Your voting history will appear here.',
              style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurface.withValues(alpha: 0.5))),
        ],
      ),
    );
  }

  // ── Vote card ─────────────────────────────────────────────────────────────────

  Widget _buildCard(
      Map<String, dynamic> vote, ColorScheme cs, bool isDk) {
    final round  = (vote['Round'] as int?) ?? 1;
    final cardBg = isDk ? const Color(0xFF102040) : Colors.white;

    return GestureDetector(
      onTap: () => _showDetails(vote),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: cs.outline.withValues(alpha: isDk ? 0.15 : 0.08)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDk ? 0.25 : 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _avatar(vote['SelectionImage'] ?? ''),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vote['SelectionName'] ?? '—',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _goldChip(vote['SelectionCode'] ?? '—'),
                        const SizedBox(width: 6),
                        _roundBadge(round),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _formatDate(vote['VotedAt']),
                            style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface
                                    .withValues(alpha: 0.45)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: cs.onSurface.withValues(alpha: 0.3)),
            ],
          ),
        ),
      ),
    );
  }
}
