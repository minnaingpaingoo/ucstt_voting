import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/admin/master_setting/add_previous_winner.dart';
import 'package:ucstt_voting/admin/master_setting/event_setup.dart';
import 'package:ucstt_voting/admin/master_setting/finalist_manager.dart';
import 'package:ucstt_voting/admin/master_setting/judge_manager.dart';
import 'package:ucstt_voting/admin/master_setting/secret_code_manager.dart';
import 'package:ucstt_voting/admin/master_setting/terms_manager.dart';
import 'package:ucstt_voting/admin/master_setting/voting_analytics.dart';
import 'package:ucstt_voting/admin/master_setting/winner_result_manager.dart';
import 'package:ucstt_voting/services/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Each widget in this file is a standalone "panel" — no Scaffold, no AppBar.
// They render directly inside the AdminDashboard right panel.
// ─────────────────────────────────────────────────────────────────────────────

// ── 0. Close Vote ─────────────────────────────────────────────────────────────
class MasterSettingCloseVote extends StatefulWidget {
  const MasterSettingCloseVote({super.key});
  @override
  State<MasterSettingCloseVote> createState() => _MasterSettingCloseVoteState();
}

class _MasterSettingCloseVoteState extends State<MasterSettingCloseVote> {
  static const _kAccent = Color(0xFFF59E0B);
  bool _isVoteClosed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final status = await DatabaseMethods().getCloseVoteStatus();
      if (mounted) setState(() { _isVoteClosed = status; _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Close Vote',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            "Enable or disable the voting system. When ON, users cannot cast votes.",
            style: GoogleFonts.inter(color: Colors.white54, fontSize: 14),
          ),
          const SizedBox(height: 32),
          _SettingCard(
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.how_to_vote_rounded,
                      color: _kAccent, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Voting Status',
                          style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(
                        _isVoteClosed
                            ? '🔒 Voting is currently CLOSED'
                            : '✅ Voting is currently OPEN',
                        style: GoogleFonts.inter(
                            color: _isVoteClosed
                                ? Colors.redAccent
                                : Colors.greenAccent,
                            fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isVoteClosed,
                  activeThumbColor: _kAccent,
                  onChanged: (val) async {
                    setState(() => _isVoteClosed = val);
                    await DatabaseMethods().closeVote(val);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── 1. Secret Code Manager (Generate + List combined) ────────────────────────
class MasterSettingSecretCodeManager extends StatelessWidget {
  const MasterSettingSecretCodeManager({super.key});
  @override
  Widget build(BuildContext context) => const SecretCodeManager();
}

// ── 3. Voting Analytics ───────────────────────────────────────────────────────
class MasterSettingAnalytics extends StatelessWidget {
  const MasterSettingAnalytics({super.key});
  @override
  Widget build(BuildContext context) => const VotingAnalytics();
}

// ── 4. Winner Result Manager ──────────────────────────────────────────────────
class MasterSettingWinnerResultManager extends StatelessWidget {
  const MasterSettingWinnerResultManager({super.key});
  @override
  Widget build(BuildContext context) => const WinnerResultManager();
}

// ── 6. Previous Winners ───────────────────────────────────────────────────────
class MasterSettingPreviousWinners extends StatelessWidget {
  const MasterSettingPreviousWinners({super.key});
  @override
  Widget build(BuildContext context) => const AddPreviousWinner();
}

// __ 7. Event Setup __________________________________________________________________
class MasterSettingFinalistManager extends StatelessWidget {
  const MasterSettingFinalistManager({super.key});
  @override
  Widget build(BuildContext context) => const FinalistManager();
}

class MasterSettingJudgeManager extends StatelessWidget {
  const MasterSettingJudgeManager({super.key});
  @override
  Widget build(BuildContext context) => const JudgeManager();
}

class MasterSettingEventSetup extends StatelessWidget {
  const MasterSettingEventSetup({super.key});
  @override
  Widget build(BuildContext context) => const EventSetup();
}

// __ 8. Terms & Conditions ____________________________________________________
class MasterSettingTermsManager extends StatelessWidget {
  const MasterSettingTermsManager({super.key});
  @override
  Widget build(BuildContext context) => const TermsManager();
}

// __ Shared card widget ────────────────────────────────────────────────────────
class _SettingCard extends StatelessWidget {
  final Widget child;
  const _SettingCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: child,
    );
  }
}
