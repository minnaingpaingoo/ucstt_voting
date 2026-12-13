import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/services/sync_service.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  // ── State ─────────────────────────────────────────────────────────────────────
  String? _userName;

  // Dynamic winner groups loaded from Firestore Settings/WinnerTitles + Winners/*
  List<_WinnerGroup> _winnerGroups = [];
  bool _winnersLoading = true;

  // Previous-year winners from 'PreviousWinners' collection
  List<Map<String, String>> _previousWinners = [];
  final PageController _prevWinnerController = PageController();
  Timer? _prevWinnerTimer;
  int _prevWinnerPage = 0;

  /// Key used to force-rebuild the category FutureBuilder on refresh.
  Key _categoryRefreshKey = UniqueKey();

  // ── Sync overlay state ───────────────────────────────────────────────────────
  bool _isSyncing = false;
  String _syncMessage = '';
  double _syncProgress = 0;

  @override
  void initState() {
    super.initState();
    _loadUserName();
    _fetchWinnerGroups();
    _fetchPreviousWinners();
  }

  // ── FAB sync ──────────────────────────────────────────────────────────────────

  /// Shows a confirmation dialog, then runs the sync with a blocking overlay.
  Future<void> _showSyncConfirmation() async {
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 56, height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.primary.withValues(alpha: 0.12),
          ),
          child: Icon(Icons.cloud_download_outlined,
              size: 30, color: cs.primary),
        ),
        title: const Text('Download & Sync',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: const Text(
          'This will download the latest data from the server and replace your current cache.\n\nDo you want to continue?',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Yes'),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true) await _startSync();
  }

  /// Runs the actual sync — shows blocking overlay, checks internet,
  /// streams progress messages, reloads all sections on success.
  Future<void> _startSync() async {
    // ── Internet check ─────────────────────────────────────────────────────
    setState(() {
      _isSyncing    = true;
      _syncMessage  = 'Checking connection…';
      _syncProgress = 0.05;
    });

    final hasInternet = await _checkInternet();
    if (!mounted) return;

    if (!hasInternet) {
      setState(() { _isSyncing = false; _syncMessage = ''; _syncProgress = 0; });
      _showNoInternetSnackBar();
      return;
    }

    // ── Sync with progress steps ───────────────────────────────────────────
    try {
      setState(() { _syncMessage = 'Connecting to server…'; _syncProgress = 0.10; });
      await Future.delayed(const Duration(milliseconds: 300));

      setState(() { _syncMessage = 'Fetching categories…';  _syncProgress = 0.25; });
      await Future.delayed(const Duration(milliseconds: 200));

      setState(() { _syncMessage = 'Downloading nominees…'; _syncProgress = 0.45; });
      await SyncService().syncData();

      if (!mounted) return;
      setState(() { _syncMessage = 'Saving data…';          _syncProgress = 0.90; });
      await Future.delayed(const Duration(milliseconds: 300));

      setState(() { _syncMessage = 'Done!';                 _syncProgress = 1.00; });
      await Future.delayed(const Duration(milliseconds: 500));
    } catch (_) {
      if (!mounted) return;
      setState(() { _isSyncing = false; _syncMessage = ''; _syncProgress = 0; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sync failed. Please try again.'),
            backgroundColor: Colors.red),
      );
      return;
    }

    if (!mounted) return;
    setState(() { _isSyncing = false; _syncMessage = ''; _syncProgress = 0; });

    // ── Reload all home sections ───────────────────────────────────────────
    setState(() {
      _previousWinners    = [];
      _winnerGroups       = [];
      _winnersLoading     = true;
      _categoryRefreshKey = UniqueKey();
    });
    await Future.wait([_fetchWinnerGroups(), _fetchPreviousWinners()]);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Text('Data synced successfully!'),
        ]),
        backgroundColor: Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showNoInternetSnackBar() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(children: [
          Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Expanded(child: Text('No internet. Using cached data.')),
        ]),
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  /// Returns true if the device has real internet (interface active + socket ping).
  Future<bool> _checkInternet() async {
    try {
      final result = await Connectivity().checkConnectivity();
      if (result.contains(ConnectivityResult.none)) return false;
      final socket = await Socket.connect('8.8.8.8', 53,
          timeout: const Duration(seconds: 5));
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _prevWinnerController.dispose();
    _prevWinnerTimer?.cancel();
    super.dispose();
  }

  // ── Data loading ─────────────────────────────────────────────────────────────

  Future<void> _loadUserName() async {
    final name = await SharedPreferenceHelper().getUserName();
    if (mounted) setState(() => _userName = name);
  }

  /// Loads winner groups — tries local cache first, falls back to Firestore.
  Future<void> _fetchWinnerGroups() async {
    try {
      // 1. Try local cache (populated by Download & Sync)
      final cached = await DatabaseMethods().getLocalCurrentWinners();
      if (cached.isNotEmpty) {
        final groups = cached.map((w) {
          final title = (w['title'] as String?) ?? '';
          final name  = (w['name']  as String?) ?? '';
          final image = (w['image'] as String?) ?? '';
          return _WinnerGroup(
            title: title,
            winner: name.isNotEmpty
                ? {'name': '$title: $name', 'image': image}
                : null,
          );
        }).toList();
        if (!mounted) return;
        setState(() {
          _winnerGroups   = groups;
          _winnersLoading = false;
        });
        return;
      }

      // 2. Fallback: fetch live from Firestore
      final titlesSnap = await FirebaseFirestore.instance
          .collection('Settings')
          .doc('WinnerTitles')
          .get();
      final titles = titlesSnap.exists
          ? List<String>.from(titlesSnap.data()?['titles'] ?? [])
          : <String>['King', 'Queen', 'Prince', 'Princess'];

      final futures = titles.map((title) async {
        final doc = await FirebaseFirestore.instance
            .collection('Winners')
            .doc(title)
            .get();
        String name = '';
        String image = '';
        if (doc.exists) {
          name  = (doc['Name']  as String?) ?? '';
          image = (doc['Image'] as String?) ?? '';
        }
        return _WinnerGroup(
          title: title,
          winner: name.isNotEmpty
              ? {'name': '$title: $name', 'image': image}
              : null,
        );
      });

      final groups = await Future.wait(futures);
      if (!mounted) return;
      setState(() {
        _winnerGroups   = groups;
        _winnersLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching winner groups: $e');
      if (mounted) setState(() => _winnersLoading = false);
    }
  }

  Future<void> _fetchPreviousWinners() async {
    try {
      // 1. Try local cache first (populated by Download & Sync)
      final cached = await DatabaseMethods().getLocalPreviousWinners();
      if (cached.isNotEmpty) {
        final results = cached
            .where((w) => (w['Name'] as String? ?? '').isNotEmpty)
            .map((w) {
          // Build display label: PrizeName > CategoryName > role doc ID
          final prizeName = (w['PrizeName'] as String? ?? '');
          final categoryName = (w['CategoryName'] as String? ?? '');
          final role = (w['role'] as String? ?? '');
          final label = prizeName.isNotEmpty
              ? prizeName
              : categoryName.isNotEmpty
                  ? categoryName
                  : role;
          return {
            'name': '$label: ${w['Name']}',
            'image': (w['Image'] as String?) ?? '',
          };
        }).toList();
        if (!mounted) return;
        setState(() {
          _previousWinners = results;
          if (_previousWinners.length > 1) _startPrevWinnerTimer();
        });
        return;
      }

      // 2. Fallback: fetch directly from Firestore (no local data yet)
      final titlesSnap = await FirebaseFirestore.instance
          .collection('Settings')
          .doc('WinnerTitles')
          .get();
      final roles = titlesSnap.exists
          ? List<String>.from(titlesSnap.data()?['titles'] ?? [])
          : <String>['King', 'Queen', 'Prince', 'Princess'];

      final results = <Map<String, String>>[];
      for (final role in roles) {
        final data = await DatabaseMethods().getPreviousWinner(role);
        if (data != null) {
          results.add({
            'name': '$role: ${data['Name']}',
            'image': (data['Image'] as String?) ?? '',
          });
        }
      }
      if (!mounted) return;
      setState(() {
        _previousWinners = results;
        if (_previousWinners.length > 1) _startPrevWinnerTimer();
      });
    } catch (e) {
      debugPrint('Error fetching previous winners: $e');
    }
  }

  void _startPrevWinnerTimer() {
    _prevWinnerTimer?.cancel();
    _prevWinnerTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      _prevWinnerPage = (_prevWinnerPage + 1) % _previousWinners.length;
      _prevWinnerController.animateToPage(
        _prevWinnerPage,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    });
  }

  // ── Widgets ──────────────────────────────────────────────────────────────────

  /// Slider card for Previous Winners — supports both local file paths and URLs.
  Widget _sliderCard(String imagePath, String name) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: cs.onSurface.withValues(alpha: 0.08),
      child: Icon(Icons.person,
          size: 80, color: cs.onSurface.withValues(alpha: 0.3)),
    );

    Widget imageWidget;
    if (imagePath.isEmpty) {
      imageWidget = placeholder;
    } else if (imagePath.startsWith('http')) {
      imageWidget = Image.network(
        imagePath,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder,
      );
    } else {
      imageWidget = Image.file(
        File(imagePath),
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder,
      );
    }

    return Card(
      margin: const EdgeInsets.all(8),
      elevation: 5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
              child: imageWidget,
            ),
          ),
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 8.0, vertical: 10.0),
            child: Text(
              name,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  /// Previous-year winners slider (loaded from Firestore 'PreviousWinners').
  Widget _buildPreviousWinnersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Previous Year Winners',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_previousWinners.isEmpty)
          _emptyStateCard(
            icon: Icons.emoji_events_outlined,
            message:
                'Previous winners not loaded yet.\nDownload data to see them.',
          )
        else
          SizedBox(
            height:
                (MediaQuery.of(context).size.height * 0.52).clamp(320.0, 480.0),
            child: PageView.builder(
              controller: _prevWinnerController,
              itemCount: _previousWinners.length,
              itemBuilder: (context, i) => _sliderCard(
                  _previousWinners[i]['image']!, _previousWinners[i]['name']!),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }

  /// Per-category nominee sliders, dynamically loaded from local cache.
  Widget _buildCategorySliders() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      key: _categoryRefreshKey,
      future: DatabaseMethods().getLocalCategories(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _emptyStateCard(
            icon: Icons.people_outline_rounded,
            message:
                'Nominee categories not found.\nTap "Download & Sync" to load them.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: snapshot.data!.map((category) {
            return _buildCategorySection(
                category['Id'] as String, category['Name'] as String);
          }).toList(),
        );
      },
    );
  }

  /// Shared empty-state card widget used when a section has no data.
  Widget _emptyStateCard({required IconData icon, required String message}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 44, color: cs.onSurface.withValues(alpha: 0.3)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.5),
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySection(String categoryId, String categoryName) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: DatabaseMethods().getLocalSelectionsByCategory(categoryId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final visible =
            snapshot.data!.where((s) => s['isVisible'] == true).toList();
        if (visible.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 20),
            Text(
              '$categoryName Nominees',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: (MediaQuery.of(context).size.height * 0.52)
                  .clamp(320.0, 480.0),
              child: _CategorySlider(selections: visible),
            ),
          ],
        );
      },
    );
  }

  /// Builds the winner section:
  /// - Groups with NO winner → auto-scrolling pending slider
  /// - Groups WITH winner   → premium gallery cards
  Widget _buildWinnerRevealSection() {
    if (_winnersLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_winnerGroups.isEmpty) {
      return _emptyStateCard(
        icon: Icons.emoji_events_outlined,
        message: 'Winner results not configured yet.',
      );
    }

    final announced = _winnerGroups.where((g) => g.winner != null).toList();
    final pending = _winnerGroups.where((g) => g.winner == null).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Pending: slider cycling through unrevealed titles ──────────────────
        if (pending.isNotEmpty) ..._buildPendingSection(pending),

        // ── Announced: gallery card per winner ────────────────────────────────
        if (announced.isNotEmpty) ..._buildAnnouncedSection(announced),
      ],
    );
  }

  List<Widget> _buildPendingSection(List<_WinnerGroup> pending) {
    final cs = Theme.of(context).colorScheme;
    return [
      const Text(
        "Who will be this year's winner?",
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(
        'Swipe to explore — results coming soon',
        style:
            TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: 0.5)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 220,
        child: _WinnerPendingSlider(groups: pending),
      ),
      const SizedBox(height: 20),
    ];
  }

  List<Widget> _buildAnnouncedSection(List<_WinnerGroup> announced) {
    return [
      const Text(
        "This Year's Winners 🏆",
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(
        'Swipe to browse all winners',
        style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        // AspectRatio 3:4 photo + ~80px name bar
        height: MediaQuery.of(context).size.width * 0.80 * (4 / 3) + 50,
        child: _WinnerAnnouncedSlider(groups: announced),
      ),
      const SizedBox(height: 20),
    ];
  }


  Widget _developerAddress() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 20),
      width: double.infinity,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Developed by: Min Naing Paing Oo',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: cs.onSurface, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Contact: naingpaingoo@gmail.com',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.65), fontSize: 16),
          ),
        ],
      ),
    );
  }

  // ── Sync blocking overlay ─────────────────────────────────────────────────────
  Widget _buildSyncOverlay() {
    final cs = Theme.of(context).colorScheme;
    return AnimatedOpacity(
      opacity: _isSyncing ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 250),
      child: IgnorePointer(
        ignoring: !_isSyncing,
        child: Container(
          color: Colors.black.withValues(alpha: 0.65),
          child: Center(
            child: Container(
              width: 300,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 30,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Animated icon
                  Container(
                    width: 68, height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withValues(alpha: 0.12),
                    ),
                    child: Icon(Icons.cloud_sync_rounded,
                        size: 34, color: cs.primary),
                  ),
                  const SizedBox(height: 20),
                  Text('Syncing Data',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface)),
                  const SizedBox(height: 6),
                  Text(
                    _syncMessage,
                    style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurface.withValues(alpha: 0.6)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  // Progress bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _syncProgress,
                      minHeight: 7,
                      backgroundColor: cs.onSurface.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${(_syncProgress * 100).toInt()}%',
                    style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.45),
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Previous year winners ──────────────────────────────────────
                _buildPreviousWinnersSection(),

                // ── Current year nominees per category ─────────────────────────
                _buildCategorySliders(),

                const SizedBox(height: 24),

                // ── Winner reveal section ──────────────────────────────────────
                _buildWinnerRevealSection(),

                // ── Developer footer (guests only) ─────────────────────────────
                if (_userName == null) _developerAddress(),
              ],
            ),
          ),
          // ── FAB ─────────────────────────────────────────────────────────────
          floatingActionButton: FloatingActionButton(
            onPressed: _isSyncing ? null : _showSyncConfirmation,
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
            elevation: 6,
            tooltip: 'Download & Sync',
            child: const Icon(Icons.cloud_download_rounded),
          ),
        ),
        // ── Full-screen blocking overlay during sync ─────────────────────────
        if (_isSyncing) _buildSyncOverlay(),
      ],
    );
  }
}

// ── Helper widget: self-contained auto-scrolling category slider ─────────────

/// Extracted as a [StatefulWidget] so each category manages its own
/// [PageController] and [Timer] without polluting [_HomeState].
class _CategorySlider extends StatefulWidget {
  final List<Map<String, dynamic>> selections;
  const _CategorySlider({required this.selections});

  @override
  State<_CategorySlider> createState() => _CategorySliderState();
}

class _CategorySliderState extends State<_CategorySlider> {
  late PageController _controller;
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    if (widget.selections.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted) return;
        _page = (_page + 1) % widget.selections.length;
        _controller.animateToPage(
          _page,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _controller,
      itemCount: widget.selections.length,
      itemBuilder: (context, index) {
        final item = widget.selections[index];
        return Card(
          margin: const EdgeInsets.all(8),
          elevation: 5,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(12)),
                  child: Builder(
                    builder: (context) {
                      final imagePath = item['Image'] as String? ?? '';
                      final cs = Theme.of(context).colorScheme;
                      final ph = Container(
                        color: cs.onSurface.withValues(alpha: 0.08),
                        child: Icon(Icons.person,
                            size: 80,
                            color: cs.onSurface.withValues(alpha: 0.3)),
                      );
                      if (imagePath.isEmpty) {
                        return ph;
                      } else if (imagePath.startsWith('http')) {
                        return Image.network(
                          imagePath,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => ph,
                        );
                      } else {
                        return Image.file(
                          File(imagePath),
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => ph,
                        );
                      }
                    },
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8.0, vertical: 10.0),
                child: Text(
                  '${item['Code']}: ${item['Name']}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Announced winner slider ───────────────────────────────────────────────────

/// Auto-scrolling PageView of all announced winners.
/// Each slide shows the full portrait photo, title badge, and winner name.
class _WinnerAnnouncedSlider extends StatefulWidget {
  final List<_WinnerGroup> groups;
  const _WinnerAnnouncedSlider({required this.groups});

  @override
  State<_WinnerAnnouncedSlider> createState() => _WinnerAnnouncedSliderState();
}

class _WinnerAnnouncedSliderState extends State<_WinnerAnnouncedSlider> {
  late PageController _ctrl;
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _ctrl = PageController(viewportFraction: 0.85);
    if (widget.groups.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted) return;
        _page = (_page + 1) % widget.groups.length;
        _ctrl.animateToPage(_page,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOut);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final photoBg =
        isDark ? const Color(0xFF0A1628) : const Color(0xFFEEF0F5);

    return PageView.builder(
      controller: _ctrl,
      itemCount: widget.groups.length,
      itemBuilder: (context, index) {
        final group = widget.groups[index];
        final imagePath = group.winner!['image'] ?? '';
        final winnerName = group.winner!['name'] ?? group.title;

        // ── Photo widget ──────────────────────────────────────────────────
        final placeholder = Container(
          color: cs.onSurface.withValues(alpha: 0.08),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.emoji_events,
                  size: 56,
                  color: const Color(0xFFFFCA28).withValues(alpha: 0.6)),
              const SizedBox(height: 8),
              Text(group.title,
                  style: TextStyle(
                      fontSize: 16,
                      color: cs.onSurface.withValues(alpha: 0.4))),
            ],
          ),
        );

        Widget photo;
        if (imagePath.isEmpty) {
          photo = placeholder;
        } else if (imagePath.startsWith('http')) {
          photo = ColoredBox(
            color: photoBg,
            child: Image.network(
              imagePath,
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) => placeholder,
            ),
          );
        } else {
          photo = ColoredBox(
            color: photoBg,
            child: Image.file(
              File(imagePath),
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) => placeholder,
            ),
          );
        }

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          elevation: 6,
          clipBehavior: Clip.antiAlias,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Column(
            children: [
              // ── Photo section ─────────────────────────────────────────
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Full photo — no cropping
                    AspectRatio(aspectRatio: 3 / 4, child: photo),
                    // Bottom gradient for legibility
                    Positioned(
                      bottom: 0, left: 0, right: 0,
                      child: Container(
                        height: 80,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.6),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Gold title badge (top-left)
                    Positioned(
                      top: 12, left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFCA28), Color(0xFFF9A825)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFFCA28)
                                  .withValues(alpha: 0.45),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            )
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.workspace_premium_rounded,
                                size: 13, color: Colors.black87),
                            const SizedBox(width: 4),
                            Text(group.title,
                                style: const TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    letterSpacing: 0.3)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ── Winner name bar ───────────────────────────────────────
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                child: Row(
                  children: [
                    const Text('🏆 ', style: TextStyle(fontSize: 18)),
                    Expanded(
                      child: Text(
                        winnerName,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────

/// Holds one winner title, whether it has been revealed, and the winner entry.
class _WinnerGroup {
  final String title;
  final Map<String, String>? winner; // null = not yet announced
  bool isRevealed = false;

  _WinnerGroup({required this.title, this.winner});
}

// ── Pending winner slider ─────────────────────────────────────────────────────

/// Auto-scrolling PageView showing titles that have no winner yet.
/// Each slide shows the title name, a "?" animation, and a "Coming Soon" badge.
class _WinnerPendingSlider extends StatefulWidget {
  final List<_WinnerGroup> groups;
  const _WinnerPendingSlider({required this.groups});

  @override
  State<_WinnerPendingSlider> createState() => _WinnerPendingSliderState();
}

class _WinnerPendingSliderState extends State<_WinnerPendingSlider>
    with SingleTickerProviderStateMixin {
  late PageController _ctrl;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _ctrl = PageController(viewportFraction: 0.85);

    // Pulsing scale animation for the "?"
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );

    if (widget.groups.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted) return;
        _page = (_page + 1) % widget.groups.length;
        _ctrl.animateToPage(_page,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulseCtrl.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PageView.builder(
      controller: _ctrl,
      itemCount: widget.groups.length,
      itemBuilder: (context, index) {
        final group = widget.groups[index];
        return AnimatedBuilder(
          animation: _pulseAnim,
          builder: (context, child) {
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              elevation: 5,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      cs.onSurface.withValues(alpha: 0.04),
                      cs.onSurface.withValues(alpha: 0.09),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Gold title badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFCA28), Color(0xFFF9A825)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFFFFCA28).withValues(alpha: 0.35),
                            blurRadius: 8,
                          )
                        ],
                      ),
                      child: Text(
                        group.title,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Pulsing "?"
                    Transform.scale(
                      scale: _pulseAnim.value,
                      child: Text(
                        '?',
                        style: TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w900,
                          color: cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Coming soon badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFCA28).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFFFCA28).withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Text(
                        'Coming Soon',
                        style: TextStyle(
                          color: Color(0xFFFFCA28),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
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
}
