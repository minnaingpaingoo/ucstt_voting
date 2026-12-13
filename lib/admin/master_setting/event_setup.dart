import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/models/event_config.dart';
import 'package:ucstt_voting/services/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Event Setup — configure event type, rounds, Top N, scoring mode.
// Lifecycle (two_round):
//   Round 1: open → closed → finished  (Finish Round 1 btn)
//   Round 2: pending → open → finished (Finish Round 2 btn, only after R1 done)
//   Event  : active → finished         (after R2 finishes)
// ─────────────────────────────────────────────────────────────────────────────

class EventSetup extends StatefulWidget {
  const EventSetup({super.key});
  @override
  State<EventSetup> createState() => _EventSetupState();
}

class _EventSetupState extends State<EventSetup> {
  // ── Palette ────────────────────────────────────────────────────────────────
  static const _kBg = Color(0xFF0D0D1A);
  static const _kCard = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);
  static const _kGreen = Color(0xFF10B981);
  static const _kRed = Color(0xFFEF4444);
  static const _kViolet = Color(0xFF8B5CF6);
  static const _kBlue = Color(0xFF3B82F6);
  static const _kGold = Color(0xFFFFCA28);

  // ── State ──────────────────────────────────────────────────────────────────
  bool _loading = true;
  bool _saving = false;
  String _eventType = 'one_round';
  int _round1TopN = 5;
  String _round1Status = 'open'; // open | closed | finished
  String _round2Status = 'pending'; // pending | open | finished
  String _round2Mode = 'judges_only';
  int _round2JudgeCount = 3;
  String _eventStatus = 'active'; // active | finished
  bool _finalistsLocked = false;
  StreamSubscription<bool>? _lockedSub;

  // ── Computed getters ───────────────────────────────────────────────────────
  bool get _r1Finished => _round1Status == 'finished';
  bool get _r2Finished => _round2Status == 'finished';
  bool get _eventFinished => _eventStatus == 'finished';
  bool get _isTwoRound => _eventType == 'two_round';

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _lockedSub =
        DatabaseMethods().getAnyFinalistsLockedStream().listen((locked) {
      if (mounted) setState(() => _finalistsLocked = locked);
    });
  }

  @override
  void dispose() {
    _lockedSub?.cancel();
    super.dispose();
  }

  // ── Data ───────────────────────────────────────────────────────────────────
  Future<void> _loadConfig() async {
    final raw = await DatabaseMethods().getEventConfig();
    final cfg = EventConfig.fromMap(raw);
    if (!mounted) return;
    setState(() {
      _eventType = cfg.eventType;
      _round1TopN = cfg.round1TopN;
      _round1Status = cfg.round1Status;
      _round2Status = cfg.round2Status;
      _round2Mode = cfg.round2ScoringMode;
      _round2JudgeCount = cfg.round2JudgeCount;
      _eventStatus = cfg.eventStatus;
      _loading = false;
    });
  }

  Future<void> _saveConfig({
    Map<String, dynamic>? extra,
    String? successMessage,
    Color successColor = _kGreen,
  }) async {
    setState(() => _saving = true);
    try {
      await DatabaseMethods().updateEventConfig({
        'eventType': _eventType,
        'round1TopN': _round1TopN,
        'round1Status': _round1Status,
        'round2Status': _round2Status,
        'round2ScoringMode': _round2Mode,
        'round2JudgeCount': _round2JudgeCount,
        'eventStatus': _eventStatus,
        ...?extra,
      });
      if (!mounted) return;
      _snack(successMessage ?? 'Settings saved.', color: successColor);
    } catch (e) {
      if (!mounted) return;
      _snack('Failed to save settings: $e', color: _kRed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String msg, {Color color = const Color(0xFF10B981)}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.inter(color: Colors.white)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
  }

  // ── Lifecycle actions ──────────────────────────────────────────────────────

  Future<void> _finishRound1() async {
    final ok = await _confirm(
      'Finish Round 1?',
      'Round 1 voting will be permanently closed. '
          'Round 2 will become available to open.',
    );
    if (!ok) return;
    setState(() {
      _round1Status = 'finished';
    });
    await _saveConfig(successMessage: 'Round 1 finished ✓');
  }

  Future<void> _finishRound2() async {
    final ok = await _confirm(
      'Finish Round 2 & End Event?',
      'Round 2 scoring will be permanently closed and the event will be '
          'marked as finished. All results will be unlocked.',
    );
    if (!ok) return;
    setState(() {
      _round2Status = 'finished';
      _eventStatus = 'finished';
    });
    await _saveConfig(
      successMessage: 'Round 2 finished — Event complete! 🏆',
      successColor: _kGold,
    );
  }

  Future<void> _resetEvent() async {
    // Step 1: first confirmation
    final ok1 = await _confirm(
      'Reset Event?',
      'This will reset Round 1, Round 2, and the event status back to the '
          'starting state so a new event cycle can begin.\n\n'
          'Vote history, results, and finalist data are NOT deleted.',
    );
    if (!ok1) return;

    // Step 2: second confirmation (danger)
    final ok2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Are you sure?',
            style:
                GoogleFonts.inter(color: _kRed, fontWeight: FontWeight.w800)),
        content: Text(
            'The event lifecycle will be fully reset.\n'
            'Rounds will re-open and the event will become active again.',
            style: GoogleFonts.inter(color: Colors.white70, fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white38))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _kRed),
            child: Text('Reset Now',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok2 != true) return;

    setState(() => _saving = true);
    await DatabaseMethods().resetEventConfig();

    // Update local state immediately
    if (mounted) {
      setState(() {
        _round1Status = 'closed';
        _round2Status = 'pending';
        _eventStatus = 'active';
        _saving = false;
      });
    }
    _snack('Event reset — ready for a new cycle! 🔄', color: _kGreen);
  }

  Future<bool> _confirm(String title, String body) async {
    final r = await showDialog<bool>(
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
                  style: GoogleFonts.inter(color: Colors.white38))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _kAccent),
            child: Text('Confirm',
                style: GoogleFonts.inter(
                    color: Colors.black, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return r == true;
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    return Container(
      color: _kBg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Event Finished Banner ──────────────────────────────────────────
          if (_eventFinished) ...[
            _eventFinishedBanner(),
            const SizedBox(height: 24),
          ],

          // ── Header ────────────────────────────────────────────────────────
          Row(children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: _kAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12)),
                child:
                    const Icon(Icons.tune_rounded, color: _kAccent, size: 22)),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Event Setup',
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                  Text('Configure event type, rounds, Top N, and scoring mode.',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 12)),
                ])),
            _SaveBtn(saving: _saving, onTap: _saveConfig),
          ]),
          const SizedBox(height: 28),

          // ── Two-column layout ──────────────────────────────────────────────
          LayoutBuilder(builder: (ctx, box) {
            final wide = box.maxWidth > 700;
            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: _leftCol()),
                    const SizedBox(width: 20),
                    Expanded(child: _rightCol()),
                  ])
                : Column(children: [
                    _leftCol(),
                    const SizedBox(height: 20),
                    _rightCol()
                  ]);
          }),
          const SizedBox(height: 28),
        ]),
      ),
    );
  }

  // ── Event Finished Banner ──────────────────────────────────────────────────

  Widget _eventFinishedBanner() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              _kGold.withValues(alpha: 0.18),
              _kAccent.withValues(alpha: 0.08)
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kGold.withValues(alpha: 0.4), width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _kGold.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.emoji_events_rounded,
                  color: _kGold, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Event Finished!',
                      style: GoogleFonts.inter(
                          color: _kGold,
                          fontSize: 16,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('All rounds are complete. Results are fully available.',
                      style: GoogleFonts.inter(
                          color: Colors.white70, fontSize: 12)),
                ])),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _resetEvent,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: Text('Reset for New Event',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700, fontSize: 13)),
              style: OutlinedButton.styleFrom(
                foregroundColor: _kRed,
                side: BorderSide(color: _kRed.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ]),
      );

  // ── Left column: Event Type + Round 1 ─────────────────────────────────────

  Widget _leftCol() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Event Type
        Row(children: [
          _secLabel('Event Type'),
          if (_finalistsLocked) ...[
            const SizedBox(width: 8),
            _lockedBadge('Finalists published'),
          ],
        ]),
        const SizedBox(height: 12),
        _card(Row(children: [
          _typeChip('One Round', 'one_round', Icons.looks_one_rounded, _kBlue),
          const SizedBox(width: 10),
          _typeChip(
              'Two Round', 'two_round', Icons.looks_two_rounded, _kViolet),
        ])),
        const SizedBox(height: 20),

        // Round 1
        _secLabel('Round 1 Settings'), const SizedBox(height: 12),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Status row
          _toggleRow(
            'Round 1 Voting',
            _round1Status == 'open',
            _kGreen,
            // Disable toggle if Round 1 is finished
            _r1Finished
                ? null
                : (v) => setState(() => _round1Status = v ? 'open' : 'closed'),
            statusText: _r1Finished
                ? 'Finished'
                : (_round1Status == 'open' ? 'Open' : 'Closed'),
            statusColor: _r1Finished
                ? _kGold
                : (_round1Status == 'open' ? _kGreen : _kRed),
          ),
          const SizedBox(height: 20),
          _topNSlider(),

          // Finish Round 1 button (two_round only, shown when closed but not finished)
          if (_isTwoRound && _round1Status == 'closed') ...[
            const SizedBox(height: 20),
            _finishBtn(
              label: 'Finish Round 1',
              icon: Icons.flag_rounded,
              color: _kAccent,
              onTap: _finishRound1,
            ),
          ],

          // Finished badge
          if (_r1Finished) ...[
            const SizedBox(height: 16),
            _doneBadge(
                'Round 1 Complete — Finalists can now be selected.', _kGold),
          ],
        ])),
      ]);

  // ── Right column: Round 2 ─────────────────────────────────────────────────

  Widget _rightCol() {
    // Determine if R2 column should be fully dimmed (one_round event)
    final twoRound = _isTwoRound;

    // R2 toggle is allowed only when R1 is finished and R2 is not yet finished
    final r2ToggleAllowed = _r1Finished && !_r2Finished;
    final r2DisabledReason = !twoRound
        ? 'Switch to Two Round event type to use Round 2.'
        : !_r1Finished
            ? 'Finish Round 1 first before opening Round 2.'
            : _r2Finished
                ? 'Round 2 is complete.'
                : null;

    return AnimatedOpacity(
      opacity: twoRound ? 1.0 : 0.35,
      duration: const Duration(milliseconds: 250),
      child: IgnorePointer(
        ignoring: !twoRound,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _secLabel('Round 2 Settings'),
          const SizedBox(height: 12),
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Round 2 Toggle
            Tooltip(
              message: r2DisabledReason ?? '',
              child: _toggleRow(
                'Round 2 Scoring',
                _round2Status == 'open',
                _kViolet,
                r2ToggleAllowed
                    ? (v) =>
                        setState(() => _round2Status = v ? 'open' : 'pending')
                    : null,
                statusText: _r2Finished
                    ? 'Finished'
                    : (_round2Status == 'open' ? 'Open' : 'Pending'),
                statusColor: _r2Finished
                    ? _kGold
                    : (_round2Status == 'open' ? _kViolet : Colors.white38),
                disabled: !r2ToggleAllowed,
              ),
            ),

            const SizedBox(height: 20),
            _scoringMode(),
            const SizedBox(height: 20),
            _judgeCountRow(),

            // Finish Round 2 button — shown when R2 is open
            if (_round2Status == 'open') ...[
              const SizedBox(height: 20),
              _finishBtn(
                label: 'Finish Round 2 & End Event',
                icon: Icons.emoji_events_rounded,
                color: _kGold,
                onTap: _finishRound2,
              ),
            ],

            // Finished badge
            if (_r2Finished) ...[
              const SizedBox(height: 16),
              _doneBadge('Round 2 Complete — Event is finished!', _kGold),
            ],

            // Warning: R2 locked until R1 done
            if (twoRound && !_r1Finished) ...[
              const SizedBox(height: 16),
              _warningBadge('Finish Round 1 first to unlock Round 2 Scoring.'),
            ],
          ])),
        ]),
      ),
    );
  }

  // ── Widgets ────────────────────────────────────────────────────────────────

  Widget _typeChip(String label, String value, IconData icon, Color color) {
    final sel = _eventType == value;
    final locked = _finalistsLocked;
    return Expanded(
        child: Tooltip(
      message: locked ? 'Locked: finalists have been published.' : '',
      child: GestureDetector(
        onTap: locked ? null : () => setState(() => _eventType = value),
        child: AnimatedOpacity(
          opacity: locked && !sel ? 0.45 : 1.0,
          duration: const Duration(milliseconds: 200),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
                color: sel
                    ? color.withValues(alpha: 0.18)
                    : Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: sel
                        ? color.withValues(alpha: 0.6)
                        : Colors.white.withValues(alpha: 0.1),
                    width: sel ? 1.5 : 1)),
            child: Stack(alignment: Alignment.topRight, children: [
              Column(children: [
                Icon(icon, color: sel ? color : Colors.white38, size: 22),
                const SizedBox(height: 6),
                Text(label,
                    style: GoogleFonts.inter(
                        color: sel ? color : Colors.white38,
                        fontSize: 13,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
              ]),
              if (locked)
                Padding(
                    padding: const EdgeInsets.only(right: 8, top: 6),
                    child: Icon(Icons.lock_rounded,
                        size: 12, color: Colors.orange.withValues(alpha: 0.7))),
            ]),
          ),
        ),
      ),
    ));
  }

  Widget _toggleRow(
    String label,
    bool isOn,
    Color activeColor,
    ValueChanged<bool>? onChanged, {
    String? statusText,
    Color? statusColor,
    bool disabled = false,
  }) {
    final sText = statusText ?? (isOn ? 'Open' : 'Closed');
    final sColor = statusColor ?? (isOn ? activeColor : _kRed);
    return Row(children: [
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: GoogleFonts.inter(
                color: disabled ? Colors.white38 : Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(sText,
            style: GoogleFonts.inter(
                color: sColor, fontSize: 12, fontWeight: FontWeight.w600)),
      ])),
      Switch(
        value: isOn,
        activeThumbColor: activeColor,
        activeTrackColor: activeColor.withValues(alpha: 0.3),
        inactiveThumbColor: Colors.white24,
        onChanged: onChanged,
      ),
    ]);
  }

  Widget _finishBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) =>
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 16),
          label: Text(label,
              style:
                  GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13)),
          style: FilledButton.styleFrom(
            backgroundColor: color.withValues(alpha: 0.18),
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: color.withValues(alpha: 0.4))),
          ),
        ),
      );

  Widget _doneBadge(String msg, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, color: color, size: 15),
          const SizedBox(width: 8),
          Expanded(
              child: Text(msg,
                  style: GoogleFonts.inter(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _warningBadge(String msg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _kAccent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kAccent.withValues(alpha: 0.25)),
        ),
        child: Row(children: [
          const Icon(Icons.info_outline_rounded, color: _kAccent, size: 14),
          const SizedBox(width: 8),
          Expanded(
              child: Text(msg,
                  style: GoogleFonts.inter(color: _kAccent, fontSize: 11))),
        ]),
      );

  Widget _lockedBadge(String msg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_rounded, color: Colors.orange, size: 11),
          const SizedBox(width: 4),
          Text(msg,
              style: GoogleFonts.inter(
                  color: Colors.orange,
                  fontSize: 10,
                  fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _topNSlider() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Top N Finalists',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8)),
              child: Text('$_round1TopN',
                  style: GoogleFonts.inter(
                      color: _kAccent,
                      fontSize: 14,
                      fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 4),
        Text('Top $_round1TopN candidates per category advance to Round 2.',
            style: GoogleFonts.inter(color: Colors.white38, fontSize: 11)),
        SliderTheme(
            data: SliderTheme.of(context).copyWith(
                activeTrackColor: _kAccent,
                inactiveTrackColor: Colors.white12,
                thumbColor: _kAccent,
                overlayColor: _kAccent.withValues(alpha: 0.15),
                trackHeight: 4),
            child: Slider(
                value: _round1TopN.toDouble(),
                min: 2,
                max: 10,
                divisions: 8,
                onChanged: (v) => setState(() => _round1TopN = v.round()))),
      ]);

  Widget _scoringMode() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Scoring Mode',
            style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Row(children: [
          _modeChip(
              'Judges Only', 'judges_only', Icons.gavel_rounded, _kViolet),
          const SizedBox(width: 10),
          _modeChip('Judges + Voters', 'both', Icons.groups_rounded, _kGreen),
        ]),
      ]);

  Widget _modeChip(String label, String value, IconData icon, Color color) {
    final sel = _round2Mode == value;
    return Expanded(
        child: GestureDetector(
      onTap: () => setState(() => _round2Mode = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
            color: sel
                ? color.withValues(alpha: 0.15)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: sel
                    ? color.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.08),
                width: sel ? 1.5 : 1)),
        child: Row(children: [
          Icon(icon, color: sel ? color : Colors.white24, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label,
                  style: GoogleFonts.inter(
                      color: sel ? color : Colors.white38,
                      fontSize: 11,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500))),
        ]),
      ),
    ));
  }

  Widget _judgeCountRow() => Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Number of Judges',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          Text(
              'Max score = $_round2JudgeCount x 100 = ${_round2JudgeCount * 100} pts',
              style: GoogleFonts.inter(color: Colors.white38, fontSize: 11)),
        ])),
        Row(children: [
          _cntBtn(
              Icons.remove_rounded,
              () => setState(() {
                    if (_round2JudgeCount > 1) _round2JudgeCount--;
                  })),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text('$_round2JudgeCount',
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800))),
          _cntBtn(Icons.add_rounded, () => setState(() => _round2JudgeCount++)),
        ]),
      ]);

  Widget _cntBtn(IconData icon, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
          child: Icon(icon, color: Colors.white70, size: 16)));

  Widget _secLabel(String t) => Text(t,
      style: GoogleFonts.inter(
          color: Colors.white54,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8));

  Widget _card(Widget child) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.07))),
      child: child);
}

// ── Save Button ───────────────────────────────────────────────────────────────
class _SaveBtn extends StatelessWidget {
  final bool saving;
  final VoidCallback onTap;
  const _SaveBtn({required this.saving, required this.onTap});
  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
      onPressed: saving ? null : onTap,
      icon: saving
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.black))
          : const Icon(Icons.save_rounded, size: 16),
      label: Text(saving ? 'Saving...' : 'Save Settings',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13)),
      style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF59E0B),
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))));
}
