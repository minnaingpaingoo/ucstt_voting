import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/user/details.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Vote Screen — always shows selection list with a live status banner.
// The vote BUTTON state is managed in details.dart via getCloseVoteStatusStream.
//
// Banner states (from EventConfig stream):
//   one_round, r1 open     → "Round 1 Voting is Open"   (green)
//   one_round, r1 closed   → "Voting is Closed"          (red)
//   one_round, r1 finished → "Voting Complete"            (amber)
//   two_round, r1 open     → "Round 1 Voting is Open"   (green)
//   two_round, r1 closed/finished + r2 pending → "Voting Closed"  (red)
//   two_round, r2 open + judges_only → "Judging in Progress"  (purple)
//   two_round, r2 open + both        → "Round 2 Voting is Open" (green)
//   r2/event finished      → "Event Complete"             (gold)
// ─────────────────────────────────────────────────────────────────────────────

class Vote extends StatefulWidget {
  const Vote({super.key});

  @override
  State<Vote> createState() => _VoteState();
}

class _VoteState extends State<Vote> {
  // ── State ─────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _categories = [];
  bool _categoriesLoading = true;

  String? _selectedCategoryId;
  String? _selectedCategoryName;

  // ── Init ──────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    final cats = await DatabaseMethods().getLocalCategories();
    if (!mounted) return;
    cats.sort((a, b) {
      final codeA = (a['Code'] as String? ?? '').toLowerCase();
      final codeB = (b['Code'] as String? ?? '').toLowerCase();
      return codeA.compareTo(codeB);
    });
    setState(() {
      _categories = cats;
      _categoriesLoading = false;
      if (cats.isNotEmpty) {
        _selectedCategoryId   = cats.first['Id']   as String?;
        _selectedCategoryName = cats.first['Name'] as String?;
      }
    });
  }

  // ── Status banner from event config ───────────────────────────────────────

  Widget _buildStatusBanner(Map<String, dynamic> cfg) {
    final eventType   = (cfg['eventType']          as String?) ?? 'one_round';
    final r1Status    = (cfg['round1Status']        as String?) ?? 'open';
    final r2Status    = (cfg['round2Status']        as String?) ?? 'pending';
    final r2Mode      = (cfg['round2ScoringMode']   as String?) ?? 'judges_only';
    final eventStatus = (cfg['eventStatus']         as String?) ?? 'active';
    final isTwoRound  = eventType == 'two_round';

    IconData icon;
    Color    color;
    String   label;

    if (eventStatus == 'finished' || r2Status == 'finished') {
      icon  = Icons.emoji_events_rounded;
      color = const Color(0xFFFFCA28);
      label = 'Event Complete — Results will be announced soon';
    } else if (isTwoRound && r2Status == 'open' && r2Mode == 'both') {
      icon  = Icons.how_to_vote_rounded;
      color = const Color(0xFF10B981);
      label = 'Round 2 Voting is Open — Cast your Round 2 vote!';
    } else if (isTwoRound && r2Status == 'open') {
      icon  = Icons.gavel_rounded;
      color = const Color(0xFF8B5CF6);
      label = 'Judging in Progress — Judges are scoring Round 2 finalists';
    } else if (isTwoRound && (r1Status == 'finished' || r1Status == 'closed')) {
      icon  = Icons.how_to_vote_rounded;
      color = const Color(0xFFEF4444);
      label = 'Round 1 Voting Closed — Waiting for Round 2 judging';
    } else if (!isTwoRound && r1Status == 'finished') {
      icon  = Icons.check_circle_rounded;
      color = const Color(0xFF10B981);
      label = 'Voting Complete — Thank you for participating!';
    } else if (r1Status == 'closed') {
      icon  = Icons.block_rounded;
      color = const Color(0xFFEF4444);
      label = 'Voting is Closed';
    } else {
      // Round 1 is open
      icon  = Icons.circle;
      color = const Color(0xFF10B981);
      label = 'Round 1 Voting is Open';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            const Center(
              child: Text('Vote Your Favourite',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 16),

            // ── Live status banner ─────────────────────────────────────────
            StreamBuilder<DocumentSnapshot>(
              stream: DatabaseMethods().getEventConfigStream(),
              builder: (context, snap) {
                if (!snap.hasData) return const SizedBox.shrink();
                final cfg = (snap.data!.data() as Map<String, dynamic>?) ?? {};
                return _buildStatusBanner(cfg);
              },
            ),

            // ── Category tabs ──────────────────────────────────────────────
            _buildCategoryTabs(),
            const SizedBox(height: 16),

            // ── Category title + instruction ───────────────────────────────
            if (_selectedCategoryName != null) ...[
              Text(_selectedCategoryName!,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.info_outline_rounded,
                    size: 15, color: cs.error.withValues(alpha: 0.8)),
                const SizedBox(width: 5),
                Text('Choose only ONE favourite',
                    style: TextStyle(
                        fontSize: 13,
                        color: cs.error.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w500)),
              ]),
              const SizedBox(height: 12),
            ],

            // ── Selection list ─────────────────────────────────────────────
            _buildSelectionList(),
          ],
        ),
      ),
    );
  }

  // ── Category tab bar ───────────────────────────────────────────────────────

  Widget _buildCategoryTabs() {
    final cs = Theme.of(context).colorScheme;

    if (_categoriesLoading) {
      return const SizedBox(
          height: 44,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    if (_categories.isEmpty) return _buildDownloadPrompt(cs);

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final cat        = _categories[i];
          final isSelected = cat['Id'] == _selectedCategoryId;
          return GestureDetector(
            onTap: () => setState(() {
              _selectedCategoryId   = cat['Id']   as String?;
              _selectedCategoryName = cat['Name'] as String?;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? cs.primary
                    : cs.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(22),
                boxShadow: isSelected
                    ? [BoxShadow(
                        color: cs.primary.withValues(alpha: 0.35),
                        blurRadius: 8, offset: const Offset(0, 3))]
                    : null,
              ),
              child: Text(cat['Name'] as String? ?? '',
                  style: TextStyle(
                      color: isSelected ? cs.onPrimary : cs.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 14)),
            ),
          );
        },
      ),
    );
  }

  // ── Selection list ─────────────────────────────────────────────────────────

  Widget _buildSelectionList() {
    if (_selectedCategoryId == null) return const SizedBox.shrink();

    return FutureBuilder<List<Map<String, dynamic>>>(
      key: ValueKey(_selectedCategoryId),
      future: DatabaseMethods().getLocalSelectionsByCategory(_selectedCategoryId!),
      builder: (context, snapshot) {
        final cs = Theme.of(context).colorScheme;

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        }

        final all   = snapshot.data ?? [];
        final items = all.where((s) => s['isVisible'] == true).toList();

        if (items.isEmpty) return _buildDownloadPrompt(cs);

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item      = items[index];
            final imagePath = (item['Image'] as String?) ?? '';

            final placeholder = Container(
              height: 110, width: 110,
              color: cs.onSurface.withValues(alpha: 0.08),
              child: Icon(Icons.person, size: 44,
                  color: cs.onSurface.withValues(alpha: 0.3)),
            );

            Widget photo;
            if (imagePath.isEmpty) {
              photo = placeholder;
            } else if (imagePath.startsWith('http')) {
              photo = Image.network(imagePath,
                  height: 110, width: 110, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => placeholder);
            } else {
              photo = Image.file(File(imagePath),
                  height: 110, width: 110, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => placeholder);
            }

            return GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => Details(
                  categoryId:  _selectedCategoryId!,
                  selectionId: item['Id']      as String? ?? '',
                  details:     item['Details'] as String? ?? '',
                  name:        item['Name']    as String? ?? '',
                  code:        item['Code']    as String? ?? '',
                  image:       item['Image']   as String? ?? '',
                ),
              )),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(
                      color: cs.onSurface.withValues(alpha: 0.07),
                      blurRadius: 10, offset: const Offset(0, 4))],
                  border: Border.all(
                      color: cs.onSurface.withValues(alpha: 0.07)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: photo),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['Name'] as String? ?? '',
                                style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text('Code No: ${item['Code'] ?? ''}',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: cs.onSurface.withValues(alpha: 0.6),
                                    fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Icon(Icons.arrow_forward_ios_rounded,
                          size: 16,
                          color: cs.onSurface.withValues(alpha: 0.3)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ── Download prompt ────────────────────────────────────────────────────────

  Widget _buildDownloadPrompt(ColorScheme cs) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 24),
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.10)),
      ),
      child: Column(children: [
        Icon(Icons.cloud_download_outlined,
            size: 52, color: cs.onSurface.withValues(alpha: 0.3)),
        const SizedBox(height: 14),
        Text('No data available',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: cs.onSurface)),
        const SizedBox(height: 8),
        Text(
          'Please go to the home screen and tap\n"Download & Sync" to load nominees.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13.5,
              color: cs.onSurface.withValues(alpha: 0.55),
              height: 1.5),
        ),
      ]),
    );
  }
}
