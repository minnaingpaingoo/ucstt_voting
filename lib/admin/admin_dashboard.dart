import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/admin/manage_category.dart';
import 'package:ucstt_voting/admin/manage_selection.dart';
import 'package:ucstt_voting/admin/master_setting/master_setting_pages.dart';
import 'package:ucstt_voting/admin/master_setting/view_all_selections_list.dart';
import 'package:ucstt_voting/admin/user_list.dart';
import 'package:ucstt_voting/admin/widget/sidebar.dart';
import 'package:ucstt_voting/services/database.dart';

// ── SPA shell ─────────────────────────────────────────────────────────────────
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  static const _kBg = Color(0xFF0D0D1A);
  static const _kMobileBreak = 600.0;

  int _selectedIndex  = 0;
  int _masterSubIndex = 0;
  bool _mobileSubPageActive = false;

  int numberOfCategories = 0;
  int numberOfSelections = 0;
  int numberOfUsers = 0;
  int numberOfVotedUsers = 0;
  bool _statsLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    final counts = await DatabaseMethods().getDashboardCounts();

    if (mounted) {
      setState(() {
        numberOfCategories = counts.categories;
        numberOfSelections = counts.selections;
        numberOfUsers = counts.users;
        numberOfVotedUsers = counts.votedUsers;
        _statsLoading = false;
      });
    }
  }

  List<Widget> _buildPages() => [
    _DashboardBody(
      loading: _statsLoading,
      categories: numberOfCategories,
      selections: numberOfSelections,
      users: numberOfUsers,
      voted: numberOfVotedUsers,
    ),
    const ManageCategory(),
    const ManageSelection(),
    const UserList(),
    MasterSettingShell(
      key: const ValueKey('master_setting_shell'),
      selectedSubIndex: _masterSubIndex,
    ),
  ];

  static const _kPageTitles = [
    'Dashboard',
    'Category Manager',
    'Selection Manager',
    'User & Class Manager',
    'Master Setting',
  ];

  static const _kMasterSubTitles = [
    'Event Setup',
    'Terms & Conditions',
    'Judge Manager',
    'Secret Code Manager',
    'Voting Analytics',
    'Finalist Manager',
    'Winner Result Manager',
    'Previous Winners',
  ];

  String get _currentTitle {
    if (_selectedIndex == 4 && _mobileSubPageActive) {
      final idx = _masterSubIndex.clamp(0, _kMasterSubTitles.length - 1);
      return _kMasterSubTitles[idx];
    }
    return _kPageTitles[_selectedIndex.clamp(0, _kPageTitles.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < _kMobileBreak;

    return Scaffold(
      backgroundColor: _kBg,
      drawer: isMobile
          ? Drawer(
              backgroundColor: const Color(0xFF12122A),
              child: Sidebar(
                selectedIndex:    _selectedIndex,
                selectedSubIndex: _masterSubIndex,
                onIndexChanged: (i) {
                  setState(() {
                    _selectedIndex = i;
                    if (i != 4) {
                      _masterSubIndex = 0;
                      _mobileSubPageActive = false;
                    }
                  });
                  Navigator.pop(context);
                },
                onSubIndexChanged: (sub) {
                  setState(() {
                    _selectedIndex       = 4;
                    _masterSubIndex      = sub;
                    _mobileSubPageActive = true;
                  });
                  Navigator.pop(context);
                },
              ),
            )
          : null,
      body: isMobile ? _buildMobileLayout() : _buildDesktopLayout(),
    );
  }

  // ── Desktop layout ──────────────────────────────────────────────────────────
  Widget _buildDesktopLayout() {
    return Row(
      children: [
        Sidebar(
          selectedIndex:    _selectedIndex,
          selectedSubIndex: _masterSubIndex,
          onIndexChanged: (i) => setState(() {
            _selectedIndex = i;
            if (i != 4) _masterSubIndex = 0;
          }),
          onSubIndexChanged: (sub) => setState(() {
            _selectedIndex  = 4;
            _masterSubIndex = sub;
          }),
        ),
        Expanded(
          child: Column(
            children: [
              if (_selectedIndex != 4) _buildDesktopHeader(),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: _buildPages(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopHeader() {
    final title = _kPageTitles[_selectedIndex.clamp(0, _kPageTitles.length - 1)];
    return Container(
      height: 60,
      color: const Color(0xFF12122A),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Text(title,
              style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white)),
          const Spacer(),
          if (_selectedIndex == 0)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white54),
              tooltip: 'Refresh stats',
              onPressed: () {
                setState(() => _statsLoading = true);
                _fetchDashboardData();
              },
            ),
        ],
      ),
    );
  }

  // ── Mobile layout ───────────────────────────────────────────────────────────
  Widget _buildMobileLayout() {
    return Column(
      children: [
        // SafeArea handles status bar height
        SafeArea(bottom: false, child: _buildMobileTopBar()),
        Expanded(child: _buildMobileContent()),
        _buildBottomNav(),
      ],
    );
  }

  Widget _buildMobileTopBar() {
    final isInSubPage = _selectedIndex == 4 && _mobileSubPageActive;
    return Container(
      height: 56,
      color: const Color(0xFF12122A),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          if (isInSubPage)
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 18),
              onPressed: () => setState(() => _mobileSubPageActive = false),
            )
          else
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu_rounded, color: Colors.white),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
          Expanded(
            child: Text(
              _currentTitle,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_selectedIndex == 0)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white54),
              onPressed: () {
                setState(() => _statsLoading = true);
                _fetchDashboardData();
              },
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _buildMobileContent() {
    // The IndexedStack MUST always stay in the tree to preserve page state.
    // The Master Setting mobile menu is shown as an overlay (Stack), not a
    // swap, so the IndexedStack — and all its children — are never destroyed.
    final showSettingsMenu = _selectedIndex == 4 && !_mobileSubPageActive;
    return Stack(
      children: [
        IndexedStack(
          index: _selectedIndex,
          children: _buildPages(),
        ),
        // Overlay the settings menu when needed; hide (not remove) otherwise
        if (showSettingsMenu)
          Positioned.fill(
            child: _MasterSettingMobileMenu(
              onSubItemTapped: (subIdx) => setState(() {
                _masterSubIndex      = subIdx;
                _mobileSubPageActive = true;
              }),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF12122A),
        border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        backgroundColor: Colors.transparent,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFFF59E0B),
        unselectedItemColor: Colors.white38,
        showSelectedLabels: true,
        showUnselectedLabels: false,
        selectedLabelStyle:
            GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600),
        unselectedLabelStyle: GoogleFonts.inter(fontSize: 10),
        onTap: (i) => setState(() {
          _selectedIndex = i;
          if (i != 4) {
            _masterSubIndex      = 0;
            _mobileSubPageActive = false;
          } else {
            _mobileSubPageActive = false;
          }
        }),
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
          BottomNavigationBarItem(
              icon: Icon(Icons.workspace_premium_rounded), label: 'Categories'),
          BottomNavigationBarItem(
              icon: Icon(Icons.how_to_vote_rounded), label: 'Selections'),
          BottomNavigationBarItem(
              icon: Icon(Icons.people_alt_rounded), label: 'Users'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings_rounded), label: 'Settings'),
        ],
      ),
    );
  }
} // end _AdminDashboardState


// ── Master Setting Mobile Menu ────────────────────────────────────────────────
class _MasterSettingMobileMenu extends StatefulWidget {
  final ValueChanged<int> onSubItemTapped;
  const _MasterSettingMobileMenu({required this.onSubItemTapped});

  @override
  State<_MasterSettingMobileMenu> createState() =>
      _MasterSettingMobileMenuState();
}

class _MasterSettingMobileMenuState extends State<_MasterSettingMobileMenu> {
  static const _kBg   = Color(0xFF0D0D1A);
  static const _kCard = Color(0xFF1A1A35);

  static const _allSubItems = [
    (idx: 0, icon: Icons.tune_rounded,            label: 'Event Setup',           color: Color(0xFF6366F1)),
    (idx: 1, icon: Icons.description_outlined,    label: 'Terms & Conditions',    color: Color(0xFF10B981)),
    (idx: 2, icon: Icons.manage_accounts_rounded, label: 'Judge Manager',         color: Color(0xFFF59E0B)),
    (idx: 3, icon: Icons.vpn_key_rounded,         label: 'Secret Code Manager',   color: Color(0xFFEC4899)),
    (idx: 4, icon: Icons.analytics_rounded,       label: 'Voting Analytics',      color: Color(0xFF3B82F6)),
    (idx: 5, icon: Icons.people_alt_rounded,      label: 'Finalist Manager',      color: Color(0xFF8B5CF6)),
    (idx: 6, icon: Icons.emoji_events_rounded,    label: 'Winner Result Manager', color: Color(0xFFEF4444)),
    (idx: 7, icon: Icons.history_edu_rounded,     label: 'Previous Winners',      color: Color(0xFF14B8A6)),
  ];

  bool _isTwoRound = false;
  StreamSubscription<DocumentSnapshot>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = DatabaseMethods().getEventConfigStream().listen((snap) {
      if (!mounted) return;
      final data = snap.data() as Map<String, dynamic>?;
      final isTwoRound = (data?['eventType'] ?? 'one_round') == 'two_round';
      if (isTwoRound != _isTwoRound) setState(() => _isTwoRound = isTwoRound);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _allSubItems
        .where((item) => item.idx != 5 || _isTwoRound)
        .toList();

    return Container(
      color: _kBg,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.15,
        ),
        itemCount: items.length,
        itemBuilder: (_, i) => _MenuCard(
          item: items[i],
          cardColor: _kCard,
          onTap: () => widget.onSubItemTapped(items[i].idx),
        ),
      ),
    );
  }
}

class _MenuCard extends StatefulWidget {
  final ({int idx, IconData icon, String label, Color color}) item;
  final Color cardColor;
  final VoidCallback onTap;
  const _MenuCard({required this.item, required this.cardColor, required this.onTap});

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.item.color;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp:   (_) { setState(() => _pressed = false); widget.onTap(); },
      onTapCancel: ()  => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        decoration: BoxDecoration(
          color: _pressed ? color.withValues(alpha: 0.12) : widget.cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _pressed
                ? color.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.07),
          ),
          boxShadow: _pressed
              ? [BoxShadow(color: color.withValues(alpha: 0.2),
                    blurRadius: 12, offset: const Offset(0, 4))]
              : [],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Icon(widget.item.icon, color: color, size: 20),
              ),
              Text(widget.item.label,
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}


// ── Master Setting Shell ──────────────────────────────────────────────────────
class MasterSettingShell extends StatefulWidget {
  final int selectedSubIndex;
  const MasterSettingShell({super.key, required this.selectedSubIndex});

  @override
  State<MasterSettingShell> createState() => _MasterSettingShellState();
}

class _MasterSettingShellState extends State<MasterSettingShell> {
  static const _routes = [
    '/event_setup',
    '/terms_manager',
    '/judge_manager',
    '/secret_code_manager',
    '/analytics',
    '/finalist_manager',
    '/winner_result_manager',
    '/previous_winners',
  ];

  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void didUpdateWidget(MasterSettingShell old) {
    super.didUpdateWidget(old);
    if (widget.selectedSubIndex != old.selectedSubIndex) {
      _navigatorKey.currentState?.pushReplacementNamed(_safeRoute());
    }
  }

  String _safeRoute() =>
      _routes[widget.selectedSubIndex.clamp(0, _routes.length - 1)];

  Route<dynamic> _onGenerateRoute(RouteSettings s) {
    Widget page;
    switch (s.name) {
      case '/event_setup':            page = const MasterSettingEventSetup();            break;
      case '/terms_manager':          page = const MasterSettingTermsManager();          break;
      case '/judge_manager':          page = const MasterSettingJudgeManager();          break;
      case '/secret_code_manager':    page = const MasterSettingSecretCodeManager();     break;
      case '/analytics':              page = const MasterSettingAnalytics();             break;
      case '/finalist_manager':       page = const MasterSettingFinalistManager();       break;
      case '/winner_result_manager':  page = const MasterSettingWinnerResultManager();   break;
      case '/previous_winners':       page = const MasterSettingPreviousWinners();       break;
      default:                        page = const MasterSettingEventSetup();
    }
    return MaterialPageRoute(builder: (_) => page, settings: s);
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: _navigatorKey,
      initialRoute: _safeRoute(),
      onGenerateRoute: _onGenerateRoute,
    );
  }
}

// ── Dashboard body ────────────────────────────────────────────────────────────
class _DashboardBody extends StatelessWidget {
  final bool loading;
  final int categories, selections, users, voted;

  const _DashboardBody({
    required this.loading,
    required this.categories,
    required this.selections,
    required this.users,
    required this.voted,
  });

  static const _kAccent = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel('Overview'),
          const SizedBox(height: 16),
          _buildStatGrid(context),
          const SizedBox(height: 36),
          Row(children: [
            _sectionLabel('Top 5 Selections by Category'),
            const Spacer(),
            TextButton.icon(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ViewAllSelectionsList())),
              icon: const Icon(Icons.open_in_new_rounded,
                  size: 14, color: Color(0xFFF59E0B)),
              label: Text('View All',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFF59E0B))),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                backgroundColor: const Color(0xFFF59E0B).withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.25)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          _buildTopSelections(),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.white38,
          letterSpacing: 1.2));

  Widget _buildStatGrid(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    final stats = [
      _StatData('Categories', categories, Icons.workspace_premium_rounded,
          const Color(0xFF6366F1), const Color(0xFF4F46E5)),
      _StatData('Selections', selections, Icons.how_to_vote_rounded,
          const Color(0xFFF59E0B), const Color(0xFFD97706)),
      _StatData('Users', users, Icons.people_alt_rounded,
          const Color(0xFF10B981), const Color(0xFF059669)),
      _StatData('Voted', voted, Icons.check_circle_rounded,
          const Color(0xFFEC4899), const Color(0xFFDB2777)),
    ];
    if (isMobile) {
      return GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.3,
        children: stats.map((s) => _StatCard(data: s)).toList(),
      );
    }
    return Wrap(
      spacing: 16, runSpacing: 16,
      children: stats.map((s) => _StatCard(data: s)).toList(),
    );
  }

  Widget _buildTopSelections() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('Categories').snapshots(),
      builder: (context, catSnap) {
        if (!catSnap.hasData) {
          return const Center(child: CircularProgressIndicator(color: _kAccent));
        }
        final cats = catSnap.data!.docs.toList()
          ..sort((a, b) {
            final aData = a.data() as Map?;
            final bData = b.data() as Map?;
            final aCode = (aData?.containsKey('CategoryCode') == true
                ? aData!['CategoryCode'] as String? : null) ?? '';
            final bCode = (bData?.containsKey('CategoryCode') == true
                ? bData!['CategoryCode'] as String? : null) ?? '';
            if (aCode.isEmpty && bCode.isEmpty) return 0;
            if (aCode.isEmpty) return 1;
            if (bCode.isEmpty) return -1;
            final aNum = int.tryParse(aCode);
            final bNum = int.tryParse(bCode);
            if (aNum != null && bNum != null) return aNum.compareTo(bNum);
            return aCode.compareTo(bCode);
          });
        return Column(
          children: cats.map((cat) => Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: _CategoryTopList(category: cat),
          )).toList(),
        );
      },
    );
  }
}

class _StatData {
  final String label;
  final int value;
  final IconData icon;
  final Color colorLight, colorDark;
  const _StatData(this.label, this.value, this.icon, this.colorLight, this.colorDark);
}

class _StatCard extends StatefulWidget {
  final _StatData data;
  const _StatCard({required this.data});
  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final isMobile = MediaQuery.of(context).size.width < 600;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: isMobile ? double.infinity : 200,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : const Color(0xFF1A1A35),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _hovered
                ? d.colorLight.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.06),
          ),
          boxShadow: _hovered
              ? [BoxShadow(color: d.colorDark.withValues(alpha: 0.25),
                    blurRadius: 20, offset: const Offset(0, 6))]
              : [],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [d.colorLight, d.colorDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(d.icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 16),
          Text('${d.value}',
              style: GoogleFonts.inter(
                  fontSize: 32, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 4),
          Text(d.label,
              style: GoogleFonts.inter(fontSize: 13, color: Colors.white54)),
        ]),
      ),
    );
  }
}

class _CategoryTopList extends StatelessWidget {
  final QueryDocumentSnapshot category;
  const _CategoryTopList({required this.category});

  static const _medals = ['🥇', '🥈', '🥉', '4', '5'];
  static const _kCard  = Color(0xFF1A1A35);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
            ),
            child: Text(category['CategoryName'],
                style: GoogleFonts.inter(
                    color: const Color(0xFFF59E0B),
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
          ),
        ),
        Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
        StreamBuilder<QuerySnapshot>(
          stream: DatabaseMethods().getTopFiveSelection(category.id),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator(
                      color: Color(0xFFF59E0B), strokeWidth: 2)));
            }
            final docs = snap.data!.docs;
            if (docs.isEmpty) {
              return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('No selections yet.',
                      style: GoogleFonts.inter(color: Colors.white38)));
            }
            final maxVotes = docs
                .map((d) => (d['Votes'] as num?)?.toInt() ?? 0)
                .fold(1, (a, b) => a > b ? a : b);

            return Column(
              children: List.generate(docs.length, (i) {
                final doc   = docs[i];
                final votes = (doc['Votes'] as num?)?.toInt() ?? 0;
                final ratio = maxVotes > 0 ? votes / maxVotes : 0.0;
                final isTop3 = i < 3;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.04))),
                    color: i == 0
                        ? const Color(0xFFF59E0B).withValues(alpha: 0.04)
                        : Colors.transparent,
                  ),
                  child: Row(children: [
                    SizedBox(
                      width: 28,
                      child: Text(_medals[i],
                          style: TextStyle(
                              fontSize: isTop3 ? 18 : 13,
                              color: isTop3 ? null : Colors.white38),
                          textAlign: TextAlign.center),
                    ),
                    const SizedBox(width: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        doc['Image'] ?? '',
                        width: 44, height: 44, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 44, height: 44,
                          color: Colors.white10,
                          child: const Icon(Icons.person,
                              color: Colors.white38, size: 24),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(doc['Name'] ?? '—',
                            style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: i == 0
                                    ? FontWeight.w600 : FontWeight.w400,
                                fontSize: 14)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: ratio.toDouble(),
                            minHeight: 4,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              i == 0 ? const Color(0xFFF59E0B)
                                  : i == 1 ? const Color(0xFF6366F1)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 14),
                    Text('$votes',
                        style: GoogleFonts.inter(
                            color: Colors.white54, fontSize: 12)),
                  ]),
                );
              }),
            );
          },
        ),
      ]),
    );
  }
}
