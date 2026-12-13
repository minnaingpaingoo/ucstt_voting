import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/user/bottom_nav/bottomnav.dart';

/// Premium Judge Dashboard with two tabs:
///   Round 1 – live vote standings (read-only)
///   Round 2 – judge scoring (0–100 per candidate, submitted per category)
class JudgeDashboard extends StatefulWidget {
  const JudgeDashboard({super.key});
  @override
  State<JudgeDashboard> createState() => _JudgeDashboardState();
}

class _JudgeDashboardState extends State<JudgeDashboard>
    with TickerProviderStateMixin {
  // ── Palette ──────────────────────────────────────────────────────────────────
  static const _kBg     = Color(0xFF0D0D1A);
  static const _kCard   = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);

  // ── State ─────────────────────────────────────────────────────────────────────
  int    _totalUsers      = 0;
  int    _votedUsers      = 0;
  bool   _loadingCounters = true;
  String? _selectedCategoryId;

  late TabController       _tabCtrl;
  late AnimationController _fadeCtrl;
  late Animation<double>   _fadeAnim;

  String get _judgeUid  => FirebaseAuth.instance.currentUser?.uid ?? '';
  String      _judgeName  = '';
  bool        _isTwoRound = false;
  StreamSubscription<DocumentSnapshot>? _eventSub;

  @override
  void initState() {
    super.initState();
    _tabCtrl  = TabController(length: 1, vsync: this);
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _loadCounters();
    _loadJudgeName();
    // Subscribe to event config to show/hide Round 2 tab
    _eventSub = DatabaseMethods().getEventConfigStream().listen((snap) {
      final data = snap.data() as Map<String, dynamic>?;
      final isTwoRound = (data?['eventType'] as String?) == 'two_round';
      _updateTabController(isTwoRound);
    });
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _tabCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _updateTabController(bool isTwoRound) {
    final newLength = isTwoRound ? 2 : 1;
    if (_tabCtrl.length == newLength && _isTwoRound == isTwoRound) return;
    final old = _tabCtrl;
    setState(() {
      _isTwoRound = isTwoRound;
      _tabCtrl    = TabController(length: newLength, vsync: this);
    });
    old.dispose();
  }

  Future<void> _loadCounters() async {
    setState(() => _loadingCounters = true);
    try {
      final counts = await DatabaseMethods().getUserParticipationCounts();
      if (mounted) {
        setState(() {
          _totalUsers      = counts.totalUsers;
          _votedUsers      = counts.votedUsers;
          _loadingCounters = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingCounters = false);
    }
  }

  Future<void> _loadJudgeName() async {
    final uid  = _judgeUid;
    if (uid.isEmpty) return;
    final name = await DatabaseMethods().getJudgeName(uid);
    if (mounted && name.isNotEmpty) setState(() => _judgeName = name);
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Sign Out',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text('Are you sure you want to sign out?',
            style: GoogleFonts.inter(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _kAccent),
            child: Text('Sign Out',
                style: GoogleFonts.inter(
                    color: Colors.black, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const BottomNav()));
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SafeArea(
          child: Column(
            children: [
              // ── Fixed header — always visible ────────────────────────────
              _buildFixedHeader(),
              // ── Tab content fills remaining space ───────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _Round1Tab(
                      totalUsers:         _totalUsers,
                      votedUsers:         _votedUsers,
                      loadingCounters:    _loadingCounters,
                      selectedCategoryId: _selectedCategoryId,
                      onCategoryChanged:  (id) => setState(() => _selectedCategoryId = id),
                      onRefresh:          _loadCounters,
                    ),
                    if (_isTwoRound)
                      _Round2Tab(judgeUid: _judgeUid, judgeName: _judgeName),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFixedHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A35), Color(0xFF0D0D1A)],
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF2A2A45), width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Title row ─────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _kAccent.withValues(alpha: 0.15),
                    border: Border.all(
                        color: _kAccent.withValues(alpha: 0.4), width: 1.5),
                  ),
                  child: const Icon(Icons.gavel_rounded,
                      color: _kAccent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Judge Dashboard',
                          style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700)),
                      if (_judgeName.isNotEmpty)
                        Text(_judgeName,
                            style: GoogleFonts.inter(
                                color: _kAccent, fontSize: 11,
                                fontWeight: FontWeight.w600))
                      else
                        Text('Live vote standings',
                            style: GoogleFonts.inter(
                                color: Colors.white54, fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sign Out',
                  icon: const Icon(Icons.logout_rounded, color: Colors.white54, size: 20),
                  onPressed: _signOut,
                ),
              ],
            ),
          ),
          // ── Tab bar ───────────────────────────────────────────────────────
          TabBar(
            controller: _tabCtrl,
            indicatorColor: _kAccent,
            indicatorWeight: 3,
            labelColor: _kAccent,
            unselectedLabelColor: Colors.white38,
            labelStyle:
                GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.inter(fontSize: 13),
            tabs: [
              const Tab(text: 'Round 1  Standings'),
              if (_isTwoRound) const Tab(text: 'Round 2  Scoring'),
            ],
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// ROUND 1 TAB — live standings
// ══════════════════════════════════════════════════════════════════════════════

class _Round1Tab extends StatelessWidget {
  final int totalUsers, votedUsers;
  final bool loadingCounters;
  final String? selectedCategoryId;
  final ValueChanged<String?> onCategoryChanged;
  final Future<void> Function() onRefresh;

  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard   = Color(0xFF1A1A35);
  static const _kGold   = Color(0xFFFFCA28);
  static const _rankColors = [
    Color(0xFFFFCA28), Color(0xFFB0BEC5), Color(0xFF8D6E63),
  ];
  static const _barColors = [
    Color(0xFFFFCA28), Color(0xFF6366F1), Color(0xFF10B981),
    Color(0xFFEC4899), Color(0xFF3B82F6), Color(0xFF8B5CF6),
  ];

  const _Round1Tab({
    required this.totalUsers,
    required this.votedUsers,
    required this.loadingCounters,
    required this.selectedCategoryId,
    required this.onCategoryChanged,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _kAccent,
      backgroundColor: _kCard,
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            _buildParticipationCard(),
            const SizedBox(height: 20),
            _buildCategoryFilter(),
            const SizedBox(height: 16),
            _buildSectionLabel(),
            const SizedBox(height: 8),
            _buildCategoryStream(),
          ],
        ),
      ),
    );
  }

  // ── Participation card ────────────────────────────────────────────────────────

  Widget _buildParticipationCard() {
    final pct = totalUsers == 0
        ? 0.0
        : (votedUsers / totalUsers).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _kAccent.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
                color: _kAccent.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 4)),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: loadingCounters
            ? const Center(
                child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(color: _kAccent)))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.people_alt_rounded,
                        color: _kAccent, size: 20),
                    const SizedBox(width: 8),
                    Text('Voter Participation',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: _kAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text('${(pct * 100).toStringAsFixed(1)}%',
                          style: GoogleFonts.inter(
                              color: _kAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: 13)),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: pct),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, val, __) => LinearProgressIndicator(
                        value: val,
                        minHeight: 14,
                        backgroundColor:
                            Colors.white.withValues(alpha: 0.06),
                        valueColor:
                            const AlwaysStoppedAnimation(_kAccent),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, children: [
                    _pill(Icons.how_to_vote_rounded,
                        '$votedUsers voted', _kAccent),
                    _pill(Icons.people_outline_rounded,
                        '$totalUsers total', Colors.white54),
                    _pill(Icons.pending_outlined,
                        '${totalUsers - votedUsers} pending',
                        Colors.blueGrey.shade300),
                  ]),
                ],
              ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: GoogleFonts.inter(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
        ],
      );

  // ── Category filter chips ─────────────────────────────────────────────────────

  Widget _buildCategoryFilter() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseMethods().getCategoriesByCodeStream(),
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.isEmpty) {
          return const SizedBox.shrink();
        }
        final cats = snap.data!;
        return SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _filterChip(null, 'All'),
              ...cats.map((c) => _filterChip(c['Id'], c['Name'])),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String? id, String label) {
    final selected = selectedCategoryId == id;
    return GestureDetector(
      onTap: () => onCategoryChanged(id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _kAccent : _kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected
                  ? _kAccent
                  : Colors.white.withValues(alpha: 0.12)),
        ),
        child: Text(label,
            style: GoogleFonts.inter(
              color: selected ? Colors.black : Colors.white70,
              fontWeight:
                  selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            )),
      ),
    );
  }

  Widget _buildSectionLabel() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          const Icon(Icons.bar_chart_rounded, color: _kAccent, size: 20),
          const SizedBox(width: 8),
          Text('Live Vote Standings',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15)),
          const Spacer(),
          Text('Sorted by votes  \u2193',
              style: GoogleFonts.inter(
                  color: Colors.white38, fontSize: 11)),
        ]),
      );

  // ── Category list ─────────────────────────────────────────────────────────────

  Widget _buildCategoryStream() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseMethods().getCategoriesByCodeStream(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: _kAccent)));
        }
        final cats = snap.data!
            .where((c) =>
                selectedCategoryId == null ||
                c['Id'] == selectedCategoryId)
            .toList();
        return Column(
          children: cats
              .asMap()
              .entries
              .map((e) => _buildCategoryCard(
                  e.value['Id'], e.value['Name'], e.key))
              .toList(),
        );
      },
    );
  }

  Widget _buildCategoryCard(
      String categoryId, String categoryName, int colorIdx) {
    final headerColor = _barColors[colorIdx % _barColors.length];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: headerColor.withValues(alpha: 0.25), width: 1),
          boxShadow: [
            BoxShadow(
                color: headerColor.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Category header row
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: headerColor.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20)),
                border: Border(
                    bottom: BorderSide(
                        color: headerColor.withValues(alpha: 0.2))),
              ),
              child: Row(children: [
                Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: headerColor, shape: BoxShape.circle)),
                const SizedBox(width: 10),
                Text(categoryName,
                    style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15)),
              ]),
            ),
            // Candidate rows
            StreamBuilder<QuerySnapshot>(
              stream: DatabaseMethods().getAllSelectionList(categoryId),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                          child: CircularProgressIndicator(
                              color: _kAccent, strokeWidth: 2)));
                }
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    final va =
                        ((a.data() as Map)['Votes'] as num?)?.toInt() ??
                            0;
                    final vb =
                        ((b.data() as Map)['Votes'] as num?)?.toInt() ??
                            0;
                    return vb.compareTo(va);
                  });
                if (docs.isEmpty) {
                  return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('No candidates yet.',
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 13)));
                }
                final maxVotes =
                    ((docs.first.data() as Map)['Votes'] as num?)
                            ?.toInt() ??
                        0;

                return Column(children: [
                  ...docs.asMap().entries.map((entry) {
                    final i = entry.key;
                    final d =
                        entry.value.data() as Map<String, dynamic>;
                    final votes =
                        (d['Votes'] as num?)?.toInt() ?? 0;
                    final ratio = maxVotes == 0
                        ? 0.0
                        : (votes / maxVotes).clamp(0.0, 1.0);
                    final barColor =
                        _barColors[colorIdx % _barColors.length];
                    final rankColor =
                        i < 3 ? _rankColors[i] : Colors.white24;
                    final imageUrl = (d['Image'] as String?) ?? '';

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Column(children: [
                        Row(children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: rankColor.withValues(
                                  alpha: i < 3 ? 0.2 : 0.08),
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: rankColor, width: 1.5),
                            ),
                            child: Center(
                                child: i == 0
                                    ? const Icon(
                                        Icons.emoji_events_rounded,
                                        size: 14,
                                        color: _kGold)
                                    : Text('${i + 1}',
                                        style: TextStyle(
                                            color: rankColor,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 11))),
                          ),
                          const SizedBox(width: 10),
                          CircleAvatar(
                            radius: 18,
                            backgroundColor:
                                barColor.withValues(alpha: 0.15),
                            backgroundImage: imageUrl.isNotEmpty
                                ? NetworkImage(imageUrl)
                                : null,
                            child: imageUrl.isEmpty
                                ? Icon(Icons.person_rounded,
                                    color: barColor, size: 18)
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(d['Name'] ?? '--',
                                    style: GoogleFonts.inter(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                Text(d['Code'] ?? '',
                                    style: GoogleFonts.inter(
                                        color: Colors.white38,
                                        fontSize: 11)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: barColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color:
                                      barColor.withValues(alpha: 0.3)),
                            ),
                            child: Text('$votes',
                                style: GoogleFonts.inter(
                                    color: barColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13)),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: ratio),
                          duration: Duration(
                              milliseconds: 600 + (i * 80)),
                          curve: Curves.easeOutCubic,
                          builder: (_, val, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: val,
                              minHeight: 6,
                              backgroundColor: Colors.white
                                  .withValues(alpha: 0.05),
                              valueColor: AlwaysStoppedAnimation(
                                  i == 0 ? _kGold : barColor),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ]),
                    );
                  }),
                  const SizedBox(height: 12),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// ROUND 2 TAB — judge scoring
// ══════════════════════════════════════════════════════════════════════════════

class _Round2Tab extends StatelessWidget {
  final String judgeUid;
  final String judgeName;
  static const _kAccent = Color(0xFFF59E0B);

  const _Round2Tab({required this.judgeUid, required this.judgeName});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String>(
      stream: DatabaseMethods().getRound2StatusString(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: _kAccent));
        }
        switch (snap.data!) {
          case 'open':     return _buildScoringUI();
          case 'finished': return _buildFinished();
          default:         return _buildNotStarted();
        }
      },
    );
  }

  Widget _buildNotStarted() => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80, height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kAccent.withValues(alpha: 0.1),
                  border: Border.all(
                      color: _kAccent.withValues(alpha: 0.3), width: 2),
                ),
                child: const Icon(Icons.military_tech_rounded,
                    color: _kAccent, size: 38),
              ),
              const SizedBox(height: 20),
              Text('Round 2 Not Started',
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 18)),
              const SizedBox(height: 8),
              Text(
                'The admin has not activated Round 2 yet.\nCheck back soon.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    color: Colors.white38, fontSize: 13),
              ),
            ],
          ),
        ),
      );

  Widget _buildFinished() => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88, height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    const Color(0xFFFFCA28).withValues(alpha: 0.25),
                    const Color(0xFFFFCA28).withValues(alpha: 0.05),
                  ]),
                  border: Border.all(
                      color: const Color(0xFFFFCA28).withValues(alpha: 0.5),
                      width: 2),
                ),
                child: const Icon(Icons.emoji_events_rounded,
                    color: Color(0xFFFFCA28), size: 42),
              ),
              const SizedBox(height: 22),
              Text('Round 2 Complete',
                  style: GoogleFonts.inter(
                      color: const Color(0xFFFFCA28),
                      fontWeight: FontWeight.w800,
                      fontSize: 20)),
              const SizedBox(height: 10),
              Text(
                'Scoring has ended.\nAll judge scores have been submitted.\nThe event results are now locked.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    color: Colors.white54, fontSize: 13, height: 1.6),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFCA28).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: const Color(0xFFFFCA28).withValues(alpha: 0.25)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_rounded,
                      color: Color(0xFFFFCA28), size: 14),
                  const SizedBox(width: 8),
                  Text('Results locked — awaiting official announcement',
                      style: GoogleFonts.inter(
                          color: const Color(0xFFFFCA28),
                          fontSize: 11, fontWeight: FontWeight.w600)),
                ]),
              ),
            ],
          ),
        ),
      );

  Widget _buildScoringUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Active banner
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: Colors.greenAccent.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Icons.circle,
                  color: Colors.greenAccent, size: 10),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Round 2 is LIVE — score each candidate from 0 to 100',
                  style: GoogleFonts.inter(
                      color: Colors.greenAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          // Per-category scoring cards
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: DatabaseMethods().getCategoriesByCodeStream(),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(
                    child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(
                            color: _kAccent)));
              }
              final cats = snap.data!;
              if (cats.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('No categories found.',
                      style: GoogleFonts.inter(
                          color: Colors.white38)),
                );
              }
              return Column(
                children: cats
                    .asMap()
                    .entries
                    .map((e) => _ScoringCategoryCard(
                          judgeUid:     judgeUid,
                          judgeName:    judgeName,
                          categoryId:   e.value['Id']   as String,
                          categoryName: e.value['Name'] as String,
                          colorIdx:     e.key,
                        ))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// SCORING CARD — one per category, per judge
// ══════════════════════════════════════════════════════════════════════════════

class _ScoringCategoryCard extends StatefulWidget {
  final String judgeUid;
  final String judgeName;
  final String categoryId;
  final String categoryName;
  final int    colorIdx;

  const _ScoringCategoryCard({
    required this.judgeUid,
    required this.judgeName,
    required this.categoryId,
    required this.categoryName,
    required this.colorIdx,
  });

  @override
  State<_ScoringCategoryCard> createState() =>
      _ScoringCategoryCardState();
}

class _ScoringCategoryCardState
    extends State<_ScoringCategoryCard> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard   = Color(0xFF1A1A35);
  static const _barColors = [
    Color(0xFFFFCA28), Color(0xFF6366F1), Color(0xFF10B981),
    Color(0xFFEC4899), Color(0xFF3B82F6), Color(0xFF8B5CF6),
  ];

  /// candidateId → score already submitted by this judge (locked)
  Map<String, int> _submitted = {};
  /// text-field controllers for unsubmitted candidates
  final Map<String, TextEditingController> _ctrls = {};

  bool _loading    = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadExistingScores();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadExistingScores() async {
    final existing = await DatabaseMethods().getJudgeScoresForCategory(
        widget.judgeUid, widget.categoryId);
    if (mounted) setState(() { _submitted = existing; _loading = false; });
  }

  Future<void> _submit(List<Map<String, dynamic>> selections) async {
    final scores = <String, int>{};
    for (final sel in selections) {
      final id = sel['id'] as String;
      if (_submitted.containsKey(id)) continue;
      final raw =
          int.tryParse(_ctrls[id]?.text.trim() ?? '');
      if (raw == null || raw < 0 || raw > 100) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Enter a score 0–100 for every candidate.'),
          backgroundColor: Colors.redAccent,
        ));
        return;
      }
      scores[id] = raw;
    }
    if (scores.isEmpty) return;

    setState(() => _submitting = true);
    try {
      await DatabaseMethods().submitRound2CategoryScores(
        judgeUid:   widget.judgeUid,
        categoryId: widget.categoryId,
        scores:     scores,
      );
      // Also write named judge attribution to Round2JudgeScores
      await DatabaseMethods().submitJudgeScores(
        widget.judgeUid,
        widget.judgeName.isNotEmpty ? widget.judgeName : widget.judgeUid,
        widget.categoryId,
        scores,
      );
      setState(() => _submitted = {..._submitted, ...scores});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Scores submitted for ${widget.categoryName}!'),
          backgroundColor: Colors.green.shade700,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.redAccent,
        ));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerColor =
        _barColors[widget.colorIdx % _barColors.length];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: headerColor.withValues(alpha: 0.25), width: 1),
          boxShadow: [
            BoxShadow(
                color: headerColor.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Category header
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: headerColor.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20)),
                border: Border(
                    bottom: BorderSide(
                        color: headerColor.withValues(alpha: 0.2))),
              ),
              child: Row(children: [
                Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: headerColor,
                        shape: BoxShape.circle)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.categoryName,
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15)),
                ),
                if (_submitted.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color:
                          Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Colors.greenAccent
                              .withValues(alpha: 0.3)),
                    ),
                    child: Text('Submitted \u2713',
                        style: GoogleFonts.inter(
                            color: Colors.greenAccent,
                            fontWeight: FontWeight.w600,
                            fontSize: 11)),
                  ),
              ]),
            ),

            // Candidate list
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                    child: CircularProgressIndicator(
                        color: _kAccent, strokeWidth: 2)),
              )
            else
              StreamBuilder<DocumentSnapshot>(
                stream: DatabaseMethods()
                    .getFinalistsStream(widget.categoryId),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                            child: CircularProgressIndicator(
                                color: _kAccent,
                                strokeWidth: 2)));
                  }
                  final data = snap.data!.data() as Map<String, dynamic>?;
                  final selections = (data?['selections'] as List<dynamic>? ?? [])
                      .map((e) => Map<String, dynamic>.from(e as Map))
                      .toList();
                  if (selections.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                          'No finalists locked yet. Please use Finalist Manager first.',
                          style: GoogleFonts.inter(
                              color: Colors.white38,
                              fontSize: 13)),
                    );
                  }

                  // Ensure controllers exist for unsubmitted finalists
                  for (final sel in selections) {
                    final id = sel['id'] as String;
                    if (!_submitted.containsKey(id) &&
                        !_ctrls.containsKey(id)) {
                      _ctrls[id] = TextEditingController();
                    }
                  }

                  final hasUnsubmitted =
                      selections.any((s) => !_submitted.containsKey(s['id'] as String));

                  return Column(children: [
                    ...selections.map((sel) {
                      final id        = sel['id']            as String;
                      final name      = sel['name']          as String? ?? '';
                      final code      = sel['selectionCode'] as String? ?? '';
                      final isLocked  = _submitted.containsKey(id);
                      final myScore   = _submitted[id];

                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                            16, 12, 16, 4),
                        child: Row(
                          crossAxisAlignment:
                              CrossAxisAlignment.center,
                          children: [
                            // Avatar placeholder (finalists don't carry images)
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: headerColor
                                  .withValues(alpha: 0.15),
                              child: Icon(Icons.person_rounded,
                                  color: headerColor, size: 18),
                            ),
                            const SizedBox(width: 12),
                            // Name + avg
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '$code  $name',
                                      style: GoogleFonts.inter(
                                          color: Colors.white,
                                          fontWeight:
                                              FontWeight.w600,
                                          fontSize: 13),
                                      maxLines: 1,
                                      overflow:
                                          TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Score input or locked badge
                            if (isLocked)
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.green
                                      .withValues(alpha: 0.12),
                                  borderRadius:
                                      BorderRadius.circular(8),
                                  border: Border.all(
                                      color: Colors.greenAccent
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Text('$myScore pts',
                                    style: GoogleFonts.inter(
                                        color: Colors.greenAccent,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                              )
                            else
                              SizedBox(
                                width: 72,
                                child: TextFormField(
                                  controller: _ctrls[id],
                                  keyboardType:
                                      TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter
                                        .digitsOnly,
                                    const _MaxValueFormatter(100),
                                  ],
                                  style: GoogleFonts.inter(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14),
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    hintText: '0-100',
                                    hintStyle: GoogleFonts.inter(
                                        color: Colors.white24,
                                        fontSize: 11),
                                    filled: true,
                                    fillColor: Colors.white
                                        .withValues(alpha: 0.06),
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                            vertical: 8,
                                            horizontal: 8),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(8),
                                        borderSide: BorderSide.none),
                                    focusedBorder: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(8),
                                        borderSide: BorderSide(
                                            color: headerColor,
                                            width: 1.5)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    }),

                    // Submit button
                    if (hasUnsubmitted)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            16, 16, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _submitting
                                ? null
                                : () => _submit(selections),
                            style: FilledButton.styleFrom(
                              backgroundColor: _kAccent,
                              disabledBackgroundColor:
                                  _kAccent.withValues(alpha: 0.4),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(12)),
                            ),
                            icon: _submitting
                                ? const SizedBox(
                                    width: 16, height: 16,
                                    child: CircularProgressIndicator(
                                        color: Colors.black,
                                        strokeWidth: 2))
                                : const Icon(
                                    Icons.check_circle_rounded,
                                    color: Colors.black, size: 18),
                            label: Text(
                              _submitting
                                  ? 'Submitting...'
                                  : 'Submit Scores',
                              style: GoogleFonts.inter(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14),
                            ),
                          ),
                        ),
                      )
                    else ...[
                      const SizedBox(height: 8),
                      _JudgeResultsPanel(categoryId: widget.categoryId, headerColor: headerColor),
                      const SizedBox(height: 12),
                    ],
                  ]);
                },
              ),
          ],
        ),
      ),
    );
  }
}

// ── Judge Results Panel — live-updating via Stream, falls back to Future ──────
// • Tier 1 (real-time): StreamBuilder on Round2Results – auto-updates as judges submit
// • Tier 2 (fallback) : FutureBuilder on Round2Finalists+Round2Candidates (old data)
class _JudgeResultsPanel extends StatefulWidget {
  final String categoryId;
  final Color  headerColor;
  const _JudgeResultsPanel({required this.categoryId, required this.headerColor});
  @override
  State<_JudgeResultsPanel> createState() => _JudgeResultsPanelState();
}

class _JudgeResultsPanelState extends State<_JudgeResultsPanel> {
  static const _gold   = Color(0xFFFFCA28);
  static const _silver = Color(0xFFB0BEC5);
  static const _bronze = Color(0xFF8D6E63);
  static const _accent = Color(0xFFF59E0B);

  late Future<List<Map<String, dynamic>>> _fallback;

  @override
  void initState() {
    super.initState();
    _fallback = DatabaseMethods().getRound2CategoryScores(widget.categoryId);
  }

  void _refreshFallback() => setState(() {
    _fallback = DatabaseMethods().getRound2CategoryScores(widget.categoryId);
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _accent.withValues(alpha: 0.2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Header ──────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
            child: Row(children: [
              const Icon(Icons.leaderboard_rounded, color: _accent, size: 16),
              const SizedBox(width: 8),
              Expanded(child: Text('Current Rankings',
                  style: GoogleFonts.inter(
                      color: _accent, fontWeight: FontWeight.w700, fontSize: 13))),
              // Live indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.greenAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.3)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.circle, color: Colors.greenAccent, size: 6),
                  const SizedBox(width: 4),
                  Text('Live', style: GoogleFonts.inter(
                      color: Colors.greenAccent, fontSize: 9, fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white38, size: 16),
                onPressed: _refreshFallback,
                tooltip: 'Refresh',
                padding: EdgeInsets.zero, constraints: const BoxConstraints(),
              ),
            ]),
          ),
          const Divider(color: Colors.white10, height: 1),

          // ── Tier 1: Real-time stream from Round2Results ──────────────────────
          StreamBuilder<QuerySnapshot>(
            stream: DatabaseMethods().getRound2ResultsStream(widget.categoryId),
            builder: (_, streamSnap) {
              // Stream has live data — use it
              if (streamSnap.hasData && streamSnap.data!.docs.isNotEmpty) {
                final docs = streamSnap.data!.docs;
                final maxAvg = (docs.first.data() as Map)['totalScore'] as double? ?? 1.0;
                return _buildList(
                  docs.asMap().entries.map((e) {
                    final d = e.value.data() as Map<String, dynamic>;
                    return {
                      'name':          d['selectionName'] ?? '',
                      'selectionCode': d['selectionCode'] ?? '',
                      'avgScore':      (d['totalScore'] as num?)?.toDouble() ?? 0.0,
                      'judgeCount':    (d['judgeCount']  as num?)?.toInt()   ?? 0,
                      'judgeScores':   <Map>[],
                    };
                  }).toList(),
                  maxAvg,
                );
              }

              // ── Tier 2: Fallback Future (Round2Finalists + Round2Candidates) ──
              return FutureBuilder<List<Map<String, dynamic>>>(
                future: _fallback,
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator(
                          color: _accent, strokeWidth: 2)),
                    );
                  }
                  if (!snap.hasData || snap.data!.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text('No results yet. Tap ↺ to refresh.',
                          style: GoogleFonts.inter(color: Colors.white38, fontSize: 12)),
                    );
                  }
                  final maxAvg = (snap.data!.first['avgScore'] as double? ?? 1.0);
                  return _buildList(snap.data!, maxAvg);
                },
              );
            },
          ),
        ]),
      ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> results, double maxAvg) {
    final children = <Widget>[];
    for (int i = 0; i < results.length; i++) {
      final r      = results[i];
      final name   = r['name']          as String? ?? '';
      final code   = r['selectionCode'] as String? ?? '';
      final avg    = r['avgScore']      as double? ?? 0.0;
      final jScores= r['judgeScores']   as List?   ?? [];
      final ratio  = maxAvg > 0 ? (avg / maxAvg).clamp(0.0, 1.0) : 0.0;
      final rColor = i == 0 ? _gold : i == 1 ? _silver : i == 2 ? _bronze : Colors.white24;

      children.add(Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: i == 0 ? _gold.withValues(alpha: 0.06) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: i == 0 ? _gold.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.04)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 24, height: 24,
              decoration: BoxDecoration(
                color: rColor.withValues(alpha: i < 3 ? 0.18 : 0.06),
                shape: BoxShape.circle,
                border: Border.all(color: rColor, width: 1.2),
              ),
              child: Center(child: i == 0
                ? const Icon(Icons.emoji_events_rounded, size: 11, color: _gold)
                : Text('${i+1}', style: TextStyle(color: rColor, fontSize: 9, fontWeight: FontWeight.w800))),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(
              code.isNotEmpty ? '$code  $name' : name,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 12),
              maxLines: 1, overflow: TextOverflow.ellipsis,
            )),
            Text(avg.toStringAsFixed(1),
                style: GoogleFonts.inter(color: rColor, fontWeight: FontWeight.w800, fontSize: 14)),
            Text(' avg', style: GoogleFonts.inter(color: Colors.white38, fontSize: 10)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio, minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.05),
              valueColor: AlwaysStoppedAnimation(rColor),
            ),
          ),
          if (jScores.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 4, runSpacing: 4, children: jScores.map<Widget>((j) {
              final jName = j['judgeName'] as String? ?? 'Judge';
              final jPts  = j['points']   as int?    ?? 0;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.headerColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: widget.headerColor.withValues(alpha: 0.2)),
                ),
                child: Text('$jName: $jPts',
                    style: GoogleFonts.inter(
                        color: widget.headerColor, fontSize: 10, fontWeight: FontWeight.w600)),
              );
            }).toList()),
          ],
        ]),
      ));
    }
    children.add(const SizedBox(height: 12));
    return Column(children: children);
  }
}


// ── Clamp text-field input to max value ───────────────────────────────────────
class _MaxValueFormatter extends TextInputFormatter {
  final int max;
  const _MaxValueFormatter(this.max);

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue old, TextEditingValue neo) {
    if (neo.text.isEmpty) return neo;
    final val = int.tryParse(neo.text);
    if (val == null) return old;
    if (val > max) {
      final s = max.toString();
      return TextEditingValue(
          text: s,
          selection: TextSelection.collapsed(offset: s.length));
    }
    return neo;
  }
}
