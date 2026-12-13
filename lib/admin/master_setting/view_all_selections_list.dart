import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ViewAllSelectionsList extends StatefulWidget {
  const ViewAllSelectionsList({super.key});

  @override
  State<ViewAllSelectionsList> createState() => _ViewAllSelectionsListState();
}

class _ViewAllSelectionsListState extends State<ViewAllSelectionsList> {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const _kBg     = Color(0xFF0D0D1A);
  static const _kSide   = Color(0xFF12122A);
  static const _kBorder = Color(0xFF252550);
  static const _kAccent = Color(0xFFF59E0B);

  // ── State ──────────────────────────────────────────────────────────────────
  String? _selectedCategoryId;
  String  _selectedCategoryName = '';
  bool    _sortByVotes = true;    // true = votes desc, false = name asc
  final   _searchCtrl = TextEditingController();
  String  _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(
        () => setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase()));
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Row(
        children: [
          // ── Category sidebar ───────────────────────────────────────────────
          _CategorySidebar(
            selectedId:   _selectedCategoryId,
            onSelected:   (id, name) => setState(() {
              _selectedCategoryId   = id;
              _selectedCategoryName = name;
              _searchCtrl.clear();
            }),
          ),

          // ── Divider ────────────────────────────────────────────────────────
          Container(width: 1, color: _kBorder),

          // ── Right panel ────────────────────────────────────────────────────
          Expanded(
            child: Column(
              children: [
                _buildToolbar(),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Toolbar (search + sort) ────────────────────────────────────────────────
  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: const BoxDecoration(
        color: _kSide,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          // ── Back button ──────────────────────────────────────────────────
          Tooltip(
            message: 'Back to Dashboard',
            child: InkWell(
              onTap: () => Navigator.of(context).pop(),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_back_ios_new_rounded,
                        color: Colors.white60, size: 13),
                    const SizedBox(width: 6),
                    Text('Dashboard',
                        style: GoogleFonts.inter(
                            color: Colors.white60, fontSize: 13)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Title
          if (_selectedCategoryId != null) ...[
            const Icon(Icons.workspace_premium_rounded, color: _kAccent, size: 18),
            const SizedBox(width: 10),
            Text(_selectedCategoryName,
                style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
            const SizedBox(width: 16),
          ] else ...[
            Text('Select a category',
                style: GoogleFonts.inter(
                    color: Colors.white38, fontSize: 14)),
            const SizedBox(width: 16),
          ],

          const Spacer(),

          // Sort toggle
          if (_selectedCategoryId != null) ...[
            _SortButton(
              label: 'Sort by Votes',
              icon: Icons.bar_chart_rounded,
              active: _sortByVotes,
              onTap: () => setState(() => _sortByVotes = true),
            ),
            const SizedBox(width: 8),
            _SortButton(
              label: 'Sort by Name',
              icon: Icons.sort_by_alpha_rounded,
              active: !_sortByVotes,
              onTap: () => setState(() => _sortByVotes = false),
            ),
            const SizedBox(width: 16),
          ],

          // Search
          SizedBox(
            width: 220,
            height: 38,
            child: TextField(
              controller: _searchCtrl,
              style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search selection…',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: Colors.white38, size: 16),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded,
                            color: Colors.white38, size: 14),
                        onPressed: _searchCtrl.clear,
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Main body ──────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_selectedCategoryId == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.arrow_back_ios_rounded, color: Colors.white12, size: 40),
            const SizedBox(height: 16),
            Text('Choose a category from the left to view its selections.',
                style: GoogleFonts.inter(color: Colors.white24, fontSize: 14)),
          ],
        ),
      );
    }

    final stream = _sortByVotes
        ? FirebaseFirestore.instance
            .collection('Categories')
            .doc(_selectedCategoryId)
            .collection('Selections')
            .orderBy('Votes', descending: true)
            .snapshots()
        : FirebaseFirestore.instance
            .collection('Categories')
            .doc(_selectedCategoryId)
            .collection('Selections')
            .orderBy('Name')
            .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: _kAccent));
        }

        var docs = snapshot.data!.docs;

        // Apply search
        if (_searchQuery.isNotEmpty) {
          docs = docs.where((d) {
            final name = (d.data() as Map<String, dynamic>)['Name']
                    ?.toString()
                    .toLowerCase() ??
                '';
            return name.contains(_searchQuery);
          }).toList();
        }

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.search_off_rounded,
                    color: Colors.white24, size: 48),
                const SizedBox(height: 12),
                Text('No selections found.',
                    style: GoogleFonts.inter(color: Colors.white38)),
              ],
            ),
          );
        }

        // Find max votes for progress bar scaling
        final allDocs = snapshot.data!.docs;
        final maxVotes = allDocs.fold<int>(0, (max, d) {
          final v = (d.data() as Map<String, dynamic>)['Votes'] as int? ?? 0;
          return v > max ? v : max;
        });

        return Column(
          children: [
            // Summary bar
            _SummaryBar(
              total: allDocs.length,
              totalVotes: allDocs.fold<int>(
                  0,
                  (int sum, d) =>
                      sum +
                      ((d.data() as Map<String, dynamic>)['Votes'] as int? ??
                          0)),
              showing: docs.length,
            ),
            // List
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final data =
                      docs[i].data() as Map<String, dynamic>;
                  final votes = data['Votes'] as int? ?? 0;
                  return _SelectionCard(
                    rank:       i + 1,
                    name:       data['Name'] ?? '—',
                    code:       data['Code'] ?? '',
                    votes:      votes,
                    maxVotes:   maxVotes,
                    imageUrl:   data['Image'] ?? '',
                    isVisible:  data['isVisible'] ?? true,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Category sidebar ──────────────────────────────────────────────────────────
class _CategorySidebar extends StatelessWidget {
  final String? selectedId;
  final void Function(String id, String name) onSelected;

  const _CategorySidebar({required this.selectedId, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Container(
        color: const Color(0xFF12122A),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Text('Categories',
                  style: GoogleFonts.inter(
                      color: Colors.white38,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2)),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('Categories')
                    .orderBy('CategoryCode')
                    .snapshots(),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: Color(0xFFF59E0B)));
                  }
                  final cats = snap.data!.docs;
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: cats.length,
                    itemBuilder: (_, i) {
                      final id   = cats[i].id;
                      final name = cats[i]['CategoryName'] as String? ?? '—';
                      final sel  = selectedId == id;
                      return _CategoryTile(
                        name:       name,
                        isSelected: sel,
                        onTap:      () => onSelected(id, name),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatefulWidget {
  final String name;
  final bool isSelected;
  final VoidCallback onTap;
  const _CategoryTile(
      {required this.name, required this.isSelected, required this.onTap});

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFF59E0B);
    final active = widget.isSelected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.13)
                : _hovered
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: active
                ? Border.all(color: accent.withValues(alpha: 0.3))
                : null,
          ),
          child: Row(
            children: [
              Icon(Icons.folder_rounded,
                  size: 16,
                  color: active ? accent : Colors.white30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.name,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? Colors.white : Colors.white60),
                    overflow: TextOverflow.ellipsis),
              ),
              if (active)
                Container(
                  width: 6, height: 6,
                  decoration: const BoxDecoration(
                      color: accent, shape: BoxShape.circle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Summary bar ───────────────────────────────────────────────────────────────
class _SummaryBar extends StatelessWidget {
  final int total, totalVotes, showing;
  const _SummaryBar(
      {required this.total,
      required this.totalVotes,
      required this.showing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      color: const Color(0xFF14142B),
      child: Row(
        children: [
          _chip(Icons.people_alt_rounded, '$total Selections', Colors.white38),
          const SizedBox(width: 16),
          _chip(Icons.how_to_vote_rounded, '$totalVotes Total Votes',
              const Color(0xFFF59E0B)),
          const Spacer(),
          if (showing != total)
            _chip(Icons.filter_list_rounded, 'Showing $showing',
                Colors.white38),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 5),
          Text(label,
              style: GoogleFonts.inter(color: color, fontSize: 12.5)),
        ],
      );
}

// ── Selection card ────────────────────────────────────────────────────────────
class _SelectionCard extends StatefulWidget {
  final int rank, votes, maxVotes;
  final String name, code, imageUrl;
  final bool isVisible;

  const _SelectionCard({
    required this.rank,
    required this.name,
    required this.code,
    required this.votes,
    required this.maxVotes,
    required this.imageUrl,
    required this.isVisible,
  });

  @override
  State<_SelectionCard> createState() => _SelectionCardState();
}

class _SelectionCardState extends State<_SelectionCard> {
  bool _hovered = false;

  Color get _rankColor {
    if (widget.rank == 1) return const Color(0xFFFFD700); // gold
    if (widget.rank == 2) return const Color(0xFFC0C0C0); // silver
    if (widget.rank == 3) return const Color(0xFFCD7F32); // bronze
    return Colors.white24;
  }

  @override
  Widget build(BuildContext context) {
    final pct = widget.maxVotes > 0 ? widget.votes / widget.maxVotes : 0.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : const Color(0xFF1A1A35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFF252550),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // ── Rank badge ───────────────────────────────────────────────
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _rankColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: _rankColor.withValues(alpha: 0.3)),
                ),
                child: Center(
                  child: Text('#${widget.rank}',
                      style: GoogleFonts.inter(
                          color: _rankColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 14),

              // ── Avatar ───────────────────────────────────────────────────
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: widget.imageUrl.isNotEmpty
                    ? Image.network(widget.imageUrl,
                        width: 52, height: 52, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholder())
                    : _placeholder(),
              ),
              const SizedBox(width: 14),

              // ── Name / code / progress ───────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(widget.name,
                              style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ),
                        if (!widget.isVisible)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color:
                                  Colors.white12,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('Hidden',
                                style: GoogleFonts.inter(
                                    color: Colors.white38, fontSize: 10)),
                          ),
                      ],
                    ),
                    if (widget.code.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(widget.code,
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 11)),
                    ],
                    const SizedBox(height: 8),
                    // Vote progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 5,
                        backgroundColor:
                            Colors.white.withValues(alpha: 0.06),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          widget.rank == 1
                              ? const Color(0xFFFFD700)
                              : widget.rank == 2
                                  ? const Color(0xFF60A5FA)
                                  : const Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),

              // ── Vote count ───────────────────────────────────────────────
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(widget.votes.toString(),
                      style: GoogleFonts.inter(
                          color: const Color(0xFFF59E0B),
                          fontSize: 22,
                          fontWeight: FontWeight.w800)),
                  Text('votes',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 11)),
                  if (widget.maxVotes > 0) ...[
                    const SizedBox(height: 2),
                    Text('${(pct * 100).toStringAsFixed(1)}%',
                        style: GoogleFonts.inter(
                            color: Colors.white24, fontSize: 11)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
        width: 52, height: 52,
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.person_rounded,
            color: Colors.white24, size: 28),
      );
}

// ── Sort toggle button ────────────────────────────────────────────────────────
class _SortButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _SortButton(
      {required this.label,
      required this.icon,
      required this.active,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFF59E0B);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14,
                color: active ? accent : Colors.white38),
            const SizedBox(width: 6),
            Text(label,
                style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight:
                        active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? accent : Colors.white38)),
          ],
        ),
      ),
    );
  }
}