import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ucstt_voting/admin/dev_panel.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/shared_pref.dart';

/// Sidebar with an expandable "Master Setting" group.
/// - [selectedIndex]   : top-level nav index (0-4)
/// - [selectedSubIndex]: active Master Setting sub-page (0-N, or -1 = none)
/// - [onIndexChanged]  : fires when a top-level item is tapped
/// - [onSubIndexChanged]: fires when a Master Setting child is tapped
class Sidebar extends StatefulWidget {
  final int selectedIndex;
  final int selectedSubIndex;
  final ValueChanged<int> onIndexChanged;
  final ValueChanged<int> onSubIndexChanged;

  const Sidebar({
    super.key,
    required this.selectedIndex,
    required this.selectedSubIndex,
    required this.onIndexChanged,
    required this.onSubIndexChanged,
  });

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  static const _kBg = Color(0xFF12122A);
  static const _kAccent = Color(0xFFF59E0B);
  static const _kHover = Color(0xFF1E1E40);

  // ── Top-level nav items ────────────────────────────────────────────────────
  static const _items = [
    _NavItem(Icons.dashboard_rounded, 'Dashboard'),
    _NavItem(Icons.workspace_premium_rounded, 'Category Manager'),
    _NavItem(Icons.how_to_vote_rounded, 'Selection Manager'),
    _NavItem(Icons.people_alt_rounded, 'User & Class Manager'),
    _NavItem(Icons.settings_rounded, 'Master Setting'),
  ];

  // ── Master Setting sub-items with their LOGICAL route index ────────────────
  // The logical index must always match _routes in admin_dashboard.dart.
  static const _allSubItems = [
    (idx: 0, icon: Icons.tune_rounded,             label: 'Event Setup'),
    (idx: 1, icon: Icons.description_outlined,     label: 'Terms & Conditions'),
    (idx: 2, icon: Icons.manage_accounts_rounded,  label: 'Judge Manager'),
    (idx: 3, icon: Icons.vpn_key_rounded,          label: 'Secret Code Manager'),
    (idx: 4, icon: Icons.analytics_rounded,        label: 'Voting Analytics'),
    (idx: 5, icon: Icons.people_alt_rounded,       label: 'Finalist Manager'),
    (idx: 6, icon: Icons.emoji_events_rounded,     label: 'Winner Result Manager'),
    (idx: 7, icon: Icons.emoji_events_outlined,    label: 'Previous Winners'),
  ];

  static const _kMasterIndex = 4;

  // ── Event-type reactive state ──────────────────────────────────────────────
  bool _isTwoRound = false; // default: hide Finalist Manager
  StreamSubscription<DocumentSnapshot>? _eventCfgSub;
  String _version = '';

  // ── Dev Panel 5-tap unlock ─────────────────────────────────────────────────
  int       _tapCount = 0;
  DateTime? _lastTap;

  /// Called each time the version chip is tapped.
  /// Triggers the passcode dialog on the 5th consecutive tap within 2 s.
  void _onVersionTap() {
    final now = DateTime.now();
    if (_lastTap == null ||
        now.difference(_lastTap!) > const Duration(seconds: 2)) {
      _tapCount = 1;
    } else {
      _tapCount++;
    }
    _lastTap = now;

    if (_tapCount >= 5) {
      _tapCount = 0;
      _lastTap  = null;
      _showPasscodeDialog();
    }
  }

  /// Passcode = "${day+7}${month+7}${year+7}".
  /// Example: 19 Jul 2026  →  (19+7)=26, (7+7)=14, (2026+7)=2033  →  "26142033"
  String _generatePasscode() {
    final now = DateTime.now();
    return '${now.day + 7}${now.month + 7}${now.year + 7}';
  }

  Future<void> _showPasscodeDialog() async {
    final controller = TextEditingController();
    bool wrong = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF13132A),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18)),
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.developer_mode_rounded,
                  color: Colors.redAccent, size: 18),
            ),
            const SizedBox(width: 10),
            Text('Dev Access',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Enter passcode to continue.',
                  style: GoogleFonts.inter(
                      color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                obscureText: true,
                autofocus: true,
                style: GoogleFonts.inter(color: Colors.white, fontSize: 18,
                    letterSpacing: 4),
                decoration: InputDecoration(
                  hintText: '••••••••',
                  hintStyle: GoogleFonts.inter(
                      color: Colors.white24, letterSpacing: 4),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                          color: wrong
                              ? Colors.redAccent
                              : Colors.white12)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                          color: wrong
                              ? Colors.redAccent
                              : Colors.white12)),
                  errorText: wrong ? 'Incorrect passcode' : null,
                ),
                onSubmitted: (_) {
                  if (controller.text.trim() == _generatePasscode()) {
                    final nav = Navigator.of(context, rootNavigator: true);
                    Navigator.pop(ctx);
                    // Close drawer if open (mobile)
                    final scaffold = Scaffold.maybeOf(context);
                    if (scaffold?.isDrawerOpen == true) {
                      scaffold!.closeDrawer();
                    }
                    nav.push(MaterialPageRoute(
                        builder: (_) => const DevPanel()));
                  } else {
                    setLocal(() => wrong = true);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white38)),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim() == _generatePasscode()) {
                  final nav = Navigator.of(context, rootNavigator: true);
                  Navigator.pop(ctx);
                  // Close drawer if open (mobile)
                  final scaffold = Scaffold.maybeOf(context);
                  if (scaffold?.isDrawerOpen == true) {
                    scaffold!.closeDrawer();
                  }
                  nav.push(MaterialPageRoute(
                      builder: (_) => const DevPanel()));
                } else {
                  setLocal(() => wrong = true);
                }
              },
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.redAccent),
              child: Text('Enter',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  @override
  void initState() {
    super.initState();
    _eventCfgSub = DatabaseMethods().getEventConfigStream().listen((snap) {
      if (!mounted) return;
      final data = snap.data() as Map<String, dynamic>?;
      final isTwoRound = (data?['eventType'] ?? 'one_round') == 'two_round';
      if (isTwoRound != _isTwoRound) {
        setState(() => _isTwoRound = isTwoRound);
      }
    });
    // Load app version from pubspec — fallback to hardcoded if unavailable
    _version = 'v1.0.0';           // shown immediately while async resolves
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = 'v${info.version}');
    }).catchError((_) {
      // Keep the hardcoded fallback — version chip is already visible
    });
  }

  @override
  void dispose() {
    _eventCfgSub?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A35),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirm Logout',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w600)),
        content: Text('Are you sure you want to log out?',
            style: GoogleFonts.inter(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child:
                Text('Cancel', style: GoogleFonts.inter(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Logout', style: GoogleFonts.inter()),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await SharedPreferenceHelper().clearUserData();
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.pushReplacementNamed(context, '/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMasterOpen = widget.selectedIndex == _kMasterIndex;

    return Container(
      width: 240,
      color: _kBg,
      child: Column(
        children: [
          // ── Logo / Branding ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.how_to_vote_rounded,
                      color: Colors.black, size: 22),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('UCSTT',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        )),
                    Text('Admin Panel',
                        style: GoogleFonts.inter(
                          color: Colors.white38,
                          fontSize: 11,
                        )),
                  ],
                ),
              ],
            ),
          ),

          Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
          const SizedBox(height: 12),

          // ── Nav Items ─────────────────────────────────────────────────────
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (int i = 0; i < _items.length; i++) ...[
                  if (i == _kMasterIndex)
                    _MasterSettingTile(
                      isSelected: widget.selectedIndex == _kMasterIndex,
                      isOpen: isMasterOpen,
                      selectedSubIndex: widget.selectedSubIndex,
                      // Hide Finalist Manager when event type is one_round
                      subItems: _allSubItems
                          .where((e) => e.idx != 5 || _isTwoRound)
                          .map((e) => (logicalIdx: e.idx,
                                       item: _NavItem(e.icon, e.label)))
                          .toList(),
                      accent: _kAccent,
                      hoverColor: _kHover,
                      onTap: () => widget.onIndexChanged(_kMasterIndex),
                      onSubTap: widget.onSubIndexChanged,
                    )
                  else
                    _NavTile(
                      item: _items[i],
                      isSelected: widget.selectedIndex == i,
                      onTap: () => widget.onIndexChanged(i),
                      accent: _kAccent,
                      hoverColor: _kHover,
                    ),
                ],
              ],
            ),
          ),

          // ── Logout Button ─────────────────────────────────────────────────
          Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: _NavTile(
              item: const _NavItem(Icons.logout_rounded, 'Logout'),
              isSelected: false,
              onTap: _logout,
              accent: Colors.redAccent,
              hoverColor: Colors.red.withValues(alpha: 0.08),
            ),
          ),

          // ── Version chip (tap 5× to unlock Dev Panel) ──────────────
          if (_version.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Center(
                child: GestureDetector(
                  onTap: _onVersionTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.2)),
                    ),
                    child: Text(
                      _version,
                      style: GoogleFonts.inter(
                        color:
                            const Color(0xFFF59E0B).withValues(alpha: 0.6),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Expandable Master Setting tile ───────────────────────────────────────────
class _MasterSettingTile extends StatefulWidget {
  final bool isSelected;
  final bool isOpen;
  final int selectedSubIndex;
  final List<({int logicalIdx, _NavItem item})> subItems;
  final Color accent;
  final Color hoverColor;
  final VoidCallback onTap;
  final ValueChanged<int> onSubTap;

  const _MasterSettingTile({
    required this.isSelected,
    required this.isOpen,
    required this.selectedSubIndex,
    required this.subItems,
    required this.accent,
    required this.hoverColor,
    required this.onTap,
    required this.onSubTap,
  });

  @override
  State<_MasterSettingTile> createState() => _MasterSettingTileState();
}

class _MasterSettingTileState extends State<_MasterSettingTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _ctrl;
  late final Animation<double> _expand;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: widget.isOpen ? 1.0 : 0.0,
    );
    _expand = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void didUpdateWidget(_MasterSettingTile old) {
    super.didUpdateWidget(old);
    if (widget.isOpen != old.isOpen) {
      widget.isOpen ? _ctrl.forward() : _ctrl.reverse();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    return Column(
      children: [
        // ── Parent tile ──────────────────────────────────────────────────────
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: active
                    ? widget.accent.withValues(alpha: 0.15)
                    : _hovered
                        ? widget.hoverColor
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: active
                    ? Border.all(color: widget.accent.withValues(alpha: 0.3))
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.settings_rounded,
                    size: 18,
                    color: active ? widget.accent : Colors.white54,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Master Setting',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? Colors.white : Colors.white70,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: widget.isOpen ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: active ? widget.accent : Colors.white38,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // ── Animated sub-item list ───────────────────────────────────────────
        SizeTransition(
          sizeFactor: _expand,
          child: Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 4),
            child: Column(
              children: [
                for (final entry in widget.subItems)
                  _SubNavTile(
                    item: entry.item,
                    // Highlight when this item's logical index is active
                    isSelected: widget.isOpen &&
                        widget.selectedSubIndex == entry.logicalIdx,
                    accent: widget.accent,
                    // Always fire the logical index so routes stay correct
                    onTap: () => widget.onSubTap(entry.logicalIdx),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Sub-nav tile (child of Master Setting) ───────────────────────────────────
class _SubNavTile extends StatefulWidget {
  final _NavItem item;
  final bool isSelected;
  final Color accent;
  final VoidCallback onTap;

  const _SubNavTile({
    required this.item,
    required this.isSelected,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_SubNavTile> createState() => _SubNavTileState();
}

class _SubNavTileState extends State<_SubNavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: active
                ? widget.accent.withValues(alpha: 0.12)
                : _hovered
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active
                ? Border.all(color: widget.accent.withValues(alpha: 0.25))
                : null,
          ),
          child: Row(
            children: [
              // Connector line dot
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: active ? widget.accent : Colors.white24,
                  shape: BoxShape.circle,
                ),
              ),
              Icon(widget.item.icon,
                  size: 15, color: active ? widget.accent : Colors.white38),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.item.label,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? Colors.white : Colors.white60,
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

// ── Data class ───────────────────────────────────────────────────────────────
class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem(this.icon, this.label);
}

// ── Individual nav tile with hover effect ────────────────────────────────────
class _NavTile extends StatefulWidget {
  final _NavItem item;
  final bool isSelected;
  final VoidCallback onTap;
  final Color accent;
  final Color hoverColor;

  const _NavTile({
    required this.item,
    required this.isSelected,
    required this.onTap,
    required this.accent,
    required this.hoverColor,
  });

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: active
                ? widget.accent.withValues(alpha: 0.15)
                : _hovered
                    ? widget.hoverColor
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: active
                ? Border.all(color: widget.accent.withValues(alpha: 0.3))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                widget.item.icon,
                size: 18,
                color: active ? widget.accent : Colors.white54,
              ),
              const SizedBox(width: 12),
              Text(
                widget.item.label,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? Colors.white : Colors.white70,
                ),
              ),
              if (active) ...[
                const Spacer(),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: widget.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
