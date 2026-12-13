import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/sync_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Developer Panel
// Access: tap the version chip 5 times → passcode dialog → this screen.
// Passcode rule: (day+7)(month+7)(year+7)  e.g. 19 Jul 2026 → "26142033"
// ─────────────────────────────────────────────────────────────────────────────

class DevPanel extends StatefulWidget {
  const DevPanel({super.key});

  @override
  State<DevPanel> createState() => _DevPanelState();
}

class _DevPanelState extends State<DevPanel> {
  static const _kBg    = Color(0xFF0A0A18);
  static const _kCard  = Color(0xFF13132A);
  static const _kRed   = Color(0xFFEF4444);
  static const _kAmber = Color(0xFFF59E0B);
  static const _kGreen = Color(0xFF10B981);

  bool _busy = false;

  // ── Helpers ────────────────────────────────────────────────────────────────

  Future<bool> _confirm(String title, String body, Color btnColor) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title,
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text(body,
            style: GoogleFonts.inter(color: Colors.white70, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(color: Colors.white38)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: btnColor),
            child: Text('Confirm',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _snack(String msg, {Color color = const Color(0xFF10B981)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.inter(color: Colors.white)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _run(Future<void> Function() action, String successMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _snack(successMsg, color: _kGreen);
    } catch (e) {
      _snack('Error: $e', color: _kRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _resetRound1() async {
    final ok = await _confirm(
      'Reset Round 1 Results?',
      '• All VoteList records will be deleted\n'
      '• Votes counter reset to 0 on all selections\n'
      '• Voted counter reset to 0 on all users\n\n'
      'This CANNOT be undone.',
      _kAmber,
    );
    if (!ok) return;
    await _run(() async {
      await DatabaseMethods().resetRound1Results();
      await SyncService.clearVotedList();
    }, 'Round 1 results cleared ✓');
  }

  Future<void> _resetRound2() async {
    final ok = await _confirm(
      'Reset Round 2 Results?',
      '• Round2VoteList records will be deleted\n'
      '• Round2Votes (judge scores) will be deleted\n'
      '• Round2Candidates will be deleted\n'
      '• Round2Finalists will be deleted\n'
      '• Round2JudgeScores will be deleted\n'
      '• Round2Results will be deleted\n'
      '• All selections re-activated (isActive = true)\n\n'
      'This CANNOT be undone.',
      _kAmber,
    );
    if (!ok) return;
    await _run(() async {
      await DatabaseMethods().resetRound2Results();
      await SyncService.clearRound2VotedList();
    }, 'Round 2 results cleared ✓');
  }

  Future<void> _resetAll() async {
    // Two-step confirmation for the nuclear option
    final ok1 = await _confirm(
      'Reset ALL Results?',
      'This will wipe ALL Round 1 AND Round 2 data:\n\n'
      '• VoteList, Round2VoteList\n'
      '• Round2JudgeScores, Round2Results\n'
      '• Votes counters reset to 0\n'
      'This CANNOT be undone.',
      _kRed,
    );
    if (!ok1) return;

    final ok2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('⚠️  Last warning',
            style: GoogleFonts.inter(
                color: _kRed, fontWeight: FontWeight.w800)),
        content: Text(
          'Are you absolutely sure?\nAll vote data for both rounds will be permanently erased.',
          style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(color: Colors.white38)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _kRed),
            child: Text('ERASE ALL',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (ok2 != true) return;

    await _run(() async {
      await DatabaseMethods().resetAllResults();
      await SyncService.clearVotedList();
      await SyncService.clearRound2VotedList();
    }, 'All results erased ✓');
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kCard,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _kRed.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.developer_mode_rounded,
                color: Color(0xFFEF4444), size: 18),
          ),
          const SizedBox(width: 10),
          Text('Developer Panel',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Warning banner ───────────────────────────────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _kRed.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _kRed.withValues(alpha: 0.3), width: 1.5),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFEF4444), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'These actions permanently delete Firestore data and '
                        'reset local caches. Use only for development and '
                        'testing. There is NO undo.',
                        style: GoogleFonts.inter(
                            color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 28),

                // ── Section label ────────────────────────────────────────────
                Text('Data Reset',
                    style: GoogleFonts.inter(
                        color: Colors.white38,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8)),
                const SizedBox(height: 14),

                // ── Reset Round 1 ────────────────────────────────────────────
                _ResetCard(
                  icon: Icons.looks_one_rounded,
                  title: 'Reset Round 1 Results',
                  subtitle:
                      'Wipes VoteList, resets selection vote counters to 0, and resets user Voted counters to 0.',
                  badgeLabel: 'Round 1',
                  badgeColor: _kAmber,
                  onTap: _busy ? null : _resetRound1,
                ),
                const SizedBox(height: 12),

                // ── Reset Round 2 ────────────────────────────────────────────
                _ResetCard(
                  icon: Icons.looks_two_rounded,
                  title: 'Reset Round 2 Results',
                  subtitle:
                      'Wipes Round2Votes, Round2Candidates, Round2Finalists, '
                      'Round2VoteList, Round2JudgeScores, Round2Results, '
                      'and re-activates all selections.',
                  badgeLabel: 'Round 2',
                  badgeColor: const Color(0xFF8B5CF6),
                  onTap: _busy ? null : _resetRound2,
                ),
                const SizedBox(height: 12),

                // ── Reset Both ───────────────────────────────────────────────
                _ResetCard(
                  icon: Icons.delete_sweep_rounded,
                  title: 'Reset Both Rounds',
                  subtitle:
                      'Full wipe of all vote data across Round 1 and Round 2.',
                  badgeLabel: 'Danger',
                  badgeColor: _kRed,
                  isDanger: true,
                  onTap: _busy ? null : _resetAll,
                ),

                const SizedBox(height: 40),
              ],
            ),
          ),

          // ── Loading overlay ───────────────────────────────────────────────
          if (_busy)
            Container(
              color: Colors.black.withValues(alpha: 0.55),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 32, vertical: 28),
                  decoration: BoxDecoration(
                    color: _kCard,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(color: _kAmber, strokeWidth: 3),
                    const SizedBox(height: 16),
                    Text('Resetting data…',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Please wait',
                        style: GoogleFonts.inter(
                            color: Colors.white38, fontSize: 12)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Reset action card ─────────────────────────────────────────────────────────

class _ResetCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final Color badgeColor;
  final bool isDanger;
  final VoidCallback? onTap;

  const _ResetCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.badgeColor,
    this.isDanger = false,
    this.onTap,
  });

  @override
  State<_ResetCard> createState() => _ResetCardState();
}

class _ResetCardState extends State<_ResetCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null;
    final borderColor = widget.isDanger
        ? widget.badgeColor.withValues(alpha: 0.35)
        : Colors.white.withValues(alpha: 0.07);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _hovered && !disabled
                ? widget.badgeColor.withValues(alpha: 0.07)
                : const Color(0xFF13132A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Row(children: [
            // Icon circle
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: widget.badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(widget.icon,
                  color: widget.badgeColor, size: 22),
            ),
            const SizedBox(width: 14),

            // Text block
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(widget.title,
                          style: GoogleFonts.inter(
                              color: disabled
                                  ? Colors.white30
                                  : Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: widget.badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                            color:
                                widget.badgeColor.withValues(alpha: 0.35)),
                      ),
                      child: Text(widget.badgeLabel,
                          style: GoogleFonts.inter(
                              color: widget.badgeColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4)),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(widget.subtitle,
                      style: GoogleFonts.inter(
                          color: disabled
                              ? Colors.white24
                              : Colors.white54,
                          fontSize: 12)),
                ],
              ),
            ),

            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded,
                color: disabled
                    ? Colors.white12
                    : widget.badgeColor.withValues(alpha: 0.6),
                size: 22),
          ]),
        ),
      ),
    );
  }
}
