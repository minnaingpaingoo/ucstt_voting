import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

class VotingAnalytics extends StatefulWidget {
  const VotingAnalytics({super.key});

  @override
  State<VotingAnalytics> createState() => _VotingAnalyticsState();
}

class _VotingAnalyticsState extends State<VotingAnalytics> {
  // ── Palette ──────────────────────────────────────────────────────────────
  static const _kBg     = Color(0xFF0D0D1A);
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);

  // ── State ─────────────────────────────────────────────────────────────────
  int _totalUsers       = 0;
  int _totalSecretCodes = 0;
  int _votedCode1       = 0;
  int _votedCode2       = 0;

  List<Map<String, dynamic>> _allVotes      = [];
  List<Map<String, dynamic>> _filteredVotes = [];
  bool   _loading     = true;
  String _searchQuery = '';
  String? _selectedCategoryId;   // null = All

  // Lookup maps built once: id → display name / color
  Map<String, String> _catNames  = {};   // categoryId → CategoryName
  Map<String, String> _catCodes  = {};   // categoryId → CategoryCode
  Map<String, String> _selNames  = {};   // selectionId → SelectionName
  Map<String, Color>  _catColors = {};   // categoryId → assigned Color

  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Data loading ──────────────────────────────────────────────────────────

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    // Build name-lookup maps first so _fetchVotes can use them
    await _fetchLookups();
    await Future.wait([_fetchCounters(), _fetchVotes()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetchCounters() async {
    final usersSnap = await DatabaseMethods().getAllUsers();
    final users     = usersSnap.docs;
    final codeCount = await DatabaseMethods().getNumberOfSecretCode();
    if (!mounted) return;
    setState(() {
      _totalUsers       = users.length;
      _votedCode1       = users.where((u) => u['Voted'] == 1).length;
      _votedCode2       = users.where((u) => u['Voted'] == 2).length;
      _totalSecretCodes = codeCount;
    });
  }

  // Pre-build category + selection name lookup maps & assign stable colors
  Future<void> _fetchLookups() async {
    final catSnap = await FirebaseFirestore.instance
        .collection('Categories')
        .get();

    // Rich palette — enough for many categories, cycles if needed
    const palette = [
      Color(0xFF6366F1), // indigo
      Color(0xFF10B981), // emerald
      Color(0xFFF59E0B), // amber
      Color(0xFFEC4899), // pink
      Color(0xFF3B82F6), // blue
      Color(0xFF8B5CF6), // violet
      Color(0xFFEF4444), // red
      Color(0xFF14B8A6), // teal
      Color(0xFFF97316), // orange
      Color(0xFF84CC16), // lime
      Color(0xFF06B6D4), // cyan
      Color(0xFFD946EF), // fuchsia
    ];

    final catMap   = <String, String>{};
    final codeMap  = <String, String>{};
    final selMap   = <String, String>{};
    final colorMap = <String, Color>{};

    // Sort categories by id for a stable order (same order = same color always)
    final sortedDocs = catSnap.docs.toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    await Future.wait(sortedDocs.asMap().entries.map((entry) async {
      final idx    = entry.key;
      final catDoc = entry.value;

      final code = (catDoc.data().containsKey('CategoryCode')
          ? catDoc['CategoryCode'] as String? ?? '' : '');
      catMap[catDoc.id]   = catDoc['CategoryName'] as String? ?? catDoc.id;
      codeMap[catDoc.id]  = code;
      colorMap[catDoc.id] = palette[idx % palette.length];

      final selSnap = await FirebaseFirestore.instance
          .collection('Categories')
          .doc(catDoc.id)
          .collection('Selections')
          .get();
      for (final s in selSnap.docs) {
        selMap[s.id] = s['Name'] as String? ?? s.id;
      }
    }));

    if (!mounted) return;
    _catNames  = catMap;
    _catCodes  = codeMap;
    _selNames  = selMap;
    _catColors = colorMap;
  }

  Future<void> _fetchVotes() async {
    final usersSnap = await FirebaseFirestore.instance
        .collection('Users')
        .get();

    final futures = usersSnap.docs.map((userDoc) async {
      final votesSnap = await FirebaseFirestore.instance
          .collection('VoteList')
          .doc(userDoc.id)
          .collection('Vote')
          .get();

      return votesSnap.docs.map((voteDoc) {
        final d = voteDoc.data();

        // Resolve category: prefer stored name, then lookup, then id, then '—'
        final catId   = d['CategoryId']   as String? ?? '';
        final catName = (d['CategoryName'] as String?)?.isNotEmpty == true
            ? d['CategoryName'] as String
            : (_catNames[catId]?.isNotEmpty == true
                ? _catNames[catId]!
                : (catId.isNotEmpty ? catId : '—'));

        // Resolve selection: prefer stored name, then lookup, then id, then '—'
        final selId   = d['SelectionId']   as String? ?? '';
        final selName = (d['SelectionName'] as String?)?.isNotEmpty == true
            ? d['SelectionName'] as String
            : (_selNames[selId]?.isNotEmpty == true
                ? _selNames[selId]!
                : (selId.isNotEmpty ? selId : '—'));

        return {
          'UserName':      d['UserName']      ?? userDoc['Name'] ?? '—',
          'CategoryId':    catId,
          'CategoryName':  catName,
          'CategoryCode':  _catCodes[catId] ?? '',
          'SelectionName': selName,
          'SelectionCode': d['SelectionCode'] ?? '—',
          'SecretCode':    d['SecretCode']    ?? '—',
          'VotedAt':       d['VotedAt'],
        };
      }).toList();
    });

    final nested = await Future.wait(futures);
    // Sort by CategoryCode numerically (matching the rest of the app)
    int numCode(String s) => int.tryParse(s) ?? 999999;
    final all = nested.expand((l) => l).toList()
      ..sort((a, b) {
        final ac = numCode(a['CategoryCode'] as String? ?? '');
        final bc = numCode(b['CategoryCode'] as String? ?? '');
        if (ac != bc) return ac.compareTo(bc);
        // Secondary: alphabetical by voter name
        return (a['UserName'] as String)
            .compareTo(b['UserName'] as String);
      });
    if (!mounted) return;
    setState(() {
      _allVotes      = all;
      _filteredVotes = all;
    });
  }

  // ── Search & filter ───────────────────────────────────────────────────────

  void _filter(String query) {
    _searchQuery = query;
    _applyFilters();
  }

  void _selectCategory(String? categoryId) {
    setState(() => _selectedCategoryId = categoryId);
    _applyFilters();
  }

  void _applyFilters() {
    int numCode(String s) => int.tryParse(s) ?? 999999;
    setState(() {
      _filteredVotes = _allVotes.where((v) {
        // Category filter
        if (_selectedCategoryId != null &&
            v['CategoryId'] != _selectedCategoryId) {
          return false;
        }
        // Search filter
        if (_searchQuery.isNotEmpty) {
          final q = _searchQuery.toLowerCase();
          return (v['UserName']      as String).toLowerCase().contains(q) ||
                 (v['SelectionName'] as String).toLowerCase().contains(q) ||
                 (v['CategoryName']  as String).toLowerCase().contains(q);
        }
        return true;
      }).toList()
        ..sort((a, b) {
          // Always keep CategoryCode order
          final ac = numCode(a['CategoryCode'] as String? ?? '');
          final bc = numCode(b['CategoryCode'] as String? ?? '');
          if (ac != bc) return ac.compareTo(bc);
          // Secondary: voter name alphabetically
          return (a['UserName'] as String)
              .compareTo(b['UserName'] as String);
        });
    });
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  int get _notVoted => _totalUsers - _votedCode1 - _votedCode2;

  // Fallback color (used only if category wasn't in lookup)
  static const _kFallback = Color(0xFF6366F1);

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: _loading ? _buildLoading() : _buildBody(),
    );
  }

  // ── Loading ───────────────────────────────────────────────────────────────

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 48, height: 48,
            child: CircularProgressIndicator(
                color: _kAccent, strokeWidth: 3),
          ),
          const SizedBox(height: 16),
          Text('Loading analytics…',
              style: GoogleFonts.inter(
                  color: Colors.white38, fontSize: 13)),
        ],
      ),
    );
  }

  // ── Main body ─────────────────────────────────────────────────────────────

  Widget _buildBody() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── LEFT PANEL — Overview ─────────────────────────────────────
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStatSection(),
                  const SizedBox(height: 16),
                  _buildProgressSection(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          const SizedBox(width: 20),

          // ── RIGHT PANEL — Search + Cards ──────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCategoryFilter(),
                const SizedBox(height: 12),
                _buildSearchBar(),
                _buildCountRow(),
                Expanded(
                  child: _filteredVotes.isEmpty
                      ? _buildEmptyVotes()
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: _filteredVotes.length,
                          itemBuilder: (_, i) =>
                              _buildVoteCard(_filteredVotes[i]),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Category filter chips ──────────────────────────────────────────────────

  Widget _buildCategoryFilter() {
    // Build sorted list of unique categories present in the votes
    final seen    = <String>{};
    final cats    = <Map<String, String>>[];
    for (final v in _allVotes) {
      final id   = v['CategoryId']   as String? ?? '';
      final name = v['CategoryName'] as String? ?? '';
      if (id.isNotEmpty && seen.add(id)) {
        cats.add({'id': id, 'name': name});
      }
    }
    // Sort chips by CategoryCode numerically — matches card order
    cats.sort((a, b) {
      int n(String s) => int.tryParse(s) ?? 999999;
      return n(_catCodes[a['id']!] ?? '')
          .compareTo(n(_catCodes[b['id']!] ?? ''));
    });

    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // ‘All’ chip
          _filterChip(
            label: 'All',
            count: _allVotes.length,
            color: Colors.white,
            selected: _selectedCategoryId == null,
            onTap: () => _selectCategory(null),
          ),
          ...cats.map((cat) {
            final id    = cat['id']!;
            final color = _catColors[id] ?? _kFallback;
            final count = _allVotes
                .where((v) => v['CategoryId'] == id)
                .length;
            return _filterChip(
              label: cat['name']!,
              count: count,
              color: color,
              selected: _selectedCategoryId == id,
              onTap: () => _selectCategory(id),
            );
          }),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required int count,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.12),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                color: selected ? color : Colors.white54,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? color.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.inter(
                  color: selected ? color : Colors.white38,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }


  // ── Stat section ──────────────────────────────────────────────────────────

  Widget _buildStatSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Overview',
            style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _statCard(
              icon: Icons.people_rounded,
              label: 'Registered',
              value: _totalUsers,
              color: const Color(0xFF3B82F6),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _statCard(
              icon: Icons.vpn_key_rounded,
              label: 'Secret Codes',
              value: _totalSecretCodes,
              color: const Color(0xFF8B5CF6),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _statCard(
              icon: Icons.how_to_vote_rounded,
              label: 'Voted Once',
              value: _votedCode1,
              color: const Color(0xFFF59E0B),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _statCard(
              icon: Icons.done_all_rounded,
              label: 'Voted Twice',
              value: _votedCode2,
              color: const Color(0xFF10B981),
            ),
          ),
        ]),
      ],
    );
  }

  Widget _statCard({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value.toString(),
                    style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
                Text(label,
                    style: GoogleFonts.inter(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // ── Voting progress ───────────────────────────────────────────────────────

  Widget _buildProgressSection() {
    final total   = _totalUsers;
    final voted   = _votedCode1 + _votedCode2;
    final notVote = _notVoted.clamp(0, total);
    final pct     = total > 0 ? voted / total : 0.0;

    return Container(
      padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF10B981).withValues(alpha: 0.15),
              const Color(0xFF6366F1).withValues(alpha: 0.08),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Voter Turnout',
                    style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    '${(pct * 100).toStringAsFixed(1)}%',
                    style: GoogleFonts.inter(
                        color: const Color(0xFF10B981),
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 10,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation(Color(0xFF10B981)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _progressLegend('Voted', voted,
                    const Color(0xFF10B981)),
                const SizedBox(width: 20),
                _progressLegend('Not Voted', notVote,
                    Colors.white24),
              ],
            ),
          ],
        )
    );
  }

  Widget _progressLegend(String label, int count, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8, height: 8,
            decoration: BoxDecoration(
                color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text('$label  ',
              style: GoogleFonts.inter(
                  color: Colors.white54, fontSize: 11)),
          Text('$count',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ],
      );

  // ── Search bar ────────────────────────────────────────────────────────────

  Widget _buildSearchBar() {
    return Container(
      height: 48,
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.search_rounded,
                color: Colors.white38, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: GoogleFonts.inter(
                    color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Search by voter, candidate, category…',
                  hintStyle: GoogleFonts.inter(
                      color: Colors.white24, fontSize: 13),
                ),
                onChanged: _filter,
              ),
            ),
            if (_searchQuery.isNotEmpty)
              IconButton(
                onPressed: () {
                  _searchCtrl.clear();
                  _filter('');
                },
                icon: const Icon(Icons.close_rounded,
                    color: Colors.white38, size: 18),
                splashRadius: 16,
              ),
          ],
        )
    );
  }

  // ── Count row ─────────────────────────────────────────────────────────────

  Widget _buildCountRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Container(
              width: 6, height: 6,
              decoration: const BoxDecoration(
                  color: _kAccent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text('${_filteredVotes.length} vote records',
                style: GoogleFonts.inter(
                    color: Colors.white54, fontSize: 12)),
          ]),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchCtrl.clear();
                _filter('');
              },
              child: Text('Clear filter',
                  style: GoogleFonts.inter(
                      color: _kAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }

  // ── Empty votes ───────────────────────────────────────────────────────────

  Widget _buildEmptyVotes() {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded,
                color: Colors.white.withValues(alpha: 0.08),
                size: 56),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No results for "$_searchQuery"'
                  : 'No vote records yet.',
              style: GoogleFonts.inter(
                  color: Colors.white38, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  // ── Vote card ─────────────────────────────────────────────────────────────

  Widget _buildVoteCard(Map<String, dynamic> vote) {
    final categoryId = vote['CategoryId']    as String? ?? '';
    final category   = vote['CategoryName']  as String? ?? '—';
    final userName   = vote['UserName']      as String? ?? '—';
    final selName    = vote['SelectionName'] as String? ?? '—';
    final selCode    = vote['SelectionCode'] as String? ?? '—';
    final secretCode = vote['SecretCode']    as String? ?? '—';

    // Stable per-category color; falls back to indigo if not yet loaded
    final color   = _catColors[categoryId] ?? _kFallback;
    final initial = category.isNotEmpty ? category[0].toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        // Slight tint of the category color mixed into the base card color
        color: Color.lerp(_kCard, color, 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Left accent strip ─────────────────────────────────
              Container(width: 4, color: color),

              // ── Card content ──────────────────────────────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category avatar
                      Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: color.withValues(alpha: 0.35)),
                        ),
                        child: Center(
                          child: Text(initial,
                              style: GoogleFonts.inter(
                                  color: color,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Info column
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Voter name
                            Text(userName,
                                style: GoogleFonts.inter(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),

                            // Category chip
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                    color: color.withValues(alpha: 0.3)),
                              ),
                              child: Text(category,
                                  style: GoogleFonts.inter(
                                      color: color,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600)),
                            ),
                            const SizedBox(height: 6),

                            // Voted for
                            Row(children: [
                              const Icon(Icons.person_pin_rounded,
                                  color: Colors.white38, size: 13),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text((selCode.isNotEmpty && selCode != '—') ? '$selCode — $selName' : selName,
                                    style: GoogleFonts.inter(
                                        color: Colors.white70,
                                        fontSize: 12),
                                    overflow: TextOverflow.ellipsis),
                              ),
                            ]),
                          ],
                        ),
                      ),

                      // Secret code badge
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                              color: color.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.vpn_key_rounded,
                                color: color, size: 11),
                            const SizedBox(height: 2),
                            Text(secretCode,
                                style: GoogleFonts.inter(
                                    color: color,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
