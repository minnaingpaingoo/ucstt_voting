import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

class UserList extends StatefulWidget {
  const UserList({super.key});

  @override
  State<UserList> createState() => _UserListState();
}

class _UserListState extends State<UserList> {
  static const _kAccent = Color(0xFFF59E0B);

  String _searchQuery = '';
  String? _selectedClass;  // null = All Classes
  String? _selectedStatus; // null = All, 'voted', 'pending'

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 1050;

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 340, child: _ClassManagerPanel()),
          VerticalDivider(
              color: Colors.white.withValues(alpha: 0.06), width: 1),
          Expanded(child: _buildUserPanel()),
        ],
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: const [
              Tab(icon: Icon(Icons.people_alt_rounded), text: 'Users'),
              Tab(icon: Icon(Icons.class_rounded), text: 'Classes'),
            ],
            labelStyle:
                GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
            indicatorColor: _kAccent,
            labelColor: _kAccent,
            unselectedLabelColor: Colors.white38,
          ),
          Expanded(
            child: TabBarView(
              children: [_buildUserPanel(), _ClassManagerPanel()],
            ),
          ),
        ],
      ),
    );
  }

  // ── User panel ───────────────────────────────────────────────────────────────
  Widget _buildUserPanel() {
    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.people_alt_rounded,
                    color: _kAccent, size: 19),
              ),
              const SizedBox(width: 12),
              Text('User & Class Manager',
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),

        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: TextField(
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search by name…',
              prefixIcon:
                  const Icon(Icons.search_rounded, color: Colors.white38),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded,
                          color: Colors.white38, size: 18),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                   : null,
            ),
            onChanged: (v) =>
                setState(() => _searchQuery = v.trim().toLowerCase()),
          ),
        ),

        // ── Filters row (Class + Status side by side) ─────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: StreamBuilder<QuerySnapshot>(
            stream: DatabaseMethods().getClassesStream(),
            builder: (context, snap) {
              final classes = snap.data?.docs ?? [];

              // Guard: reset if selected doc ID no longer exists
              final validIds = classes.map((c) => c.id).toSet();
              if (_selectedClass != null &&
                  !validIds.contains(_selectedClass)) {
                WidgetsBinding.instance.addPostFrameCallback(
                    (_) => setState(() => _selectedClass = null));
              }
              final safeValue =
                  (_selectedClass != null && validIds.contains(_selectedClass))
                      ? _selectedClass
                      : null;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─ Class filter ────────────────────────────────────────
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: safeValue,
                      dropdownColor: const Color(0xFF1A1A35),
                      style:
                          GoogleFonts.inter(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.filter_list_rounded,
                            color: Colors.white38, size: 18),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        suffixIcon: _selectedClass != null
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded,
                                    color: Colors.white38, size: 16),
                                onPressed: () =>
                                    setState(() => _selectedClass = null),
                              )
                            : null,
                      ),
                      hint: Text('All Classes',
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 13)),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All Classes',
                              style: GoogleFonts.inter(
                                  color: Colors.white54, fontSize: 13)),
                        ),
                        ...classes.map((cls) {
                          final data = cls.data() as Map<String, dynamic>;
                          final code = data['ClassCode'] ?? '';
                          final name = data['ClassName'] ?? '';
                          final major = data['MajorName'] ?? '';
                          final parts = [
                            if (code.isNotEmpty) code,
                            name,
                            if (major.isNotEmpty) major
                          ];
                          return DropdownMenuItem<String?>(
                            value: cls.id,
                            child: Text(parts.join(' – '),
                                style: GoogleFonts.inter(
                                    color: Colors.white, fontSize: 13)),
                          );
                        }),
                      ],
                      onChanged: (v) => setState(() => _selectedClass = v),
                    ),
                  ),

                  const SizedBox(width: 10),

                  // ─ Status filter ───────────────────────────────────
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _selectedStatus,
                      dropdownColor: const Color(0xFF1A1A35),
                      style:
                          GoogleFonts.inter(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.how_to_vote_outlined,
                            color: Colors.white38, size: 18),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        suffixIcon: _selectedStatus != null
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded,
                                    color: Colors.white38, size: 16),
                                onPressed: () =>
                                    setState(() => _selectedStatus = null),
                              )
                            : null,
                      ),
                      hint: Text('All Status',
                          style: GoogleFonts.inter(
                              color: Colors.white38, fontSize: 13)),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All Status',
                              style: GoogleFonts.inter(
                                  color: Colors.white54, fontSize: 13)),
                        ),
                        DropdownMenuItem<String?>(
                          value: 'voted',
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_rounded,
                                  color: Colors.greenAccent, size: 14),
                              const SizedBox(width: 8),
                              Text('Voted',
                                  style: GoogleFonts.inter(
                                      color: Colors.greenAccent, fontSize: 13)),
                            ],
                          ),
                        ),
                        DropdownMenuItem<String?>(
                          value: 'pending',
                          child: Row(
                            children: [
                              const Icon(Icons.radio_button_unchecked_rounded,
                                  color: Colors.white38, size: 14),
                              const SizedBox(width: 8),
                              Text('Pending',
                                  style: GoogleFonts.inter(
                                      color: Colors.white54, fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _selectedStatus = v),
                    ),
                  ),
                ],
              );
            },
          ),
        ),

        const SizedBox(height: 10),

        // ── User list ─────────────────────────────────────────────────────────
        Expanded(
          child: StreamBuilder(
            stream: DatabaseMethods().fetchUsers(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: _kAccent));
              }
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return _emptyState(Icons.people_outline, 'No users found', '');
              }

              // Build a docId → ClassName lookup from the classes stream
              // We embed a nested StreamBuilder so the lookup is always fresh
              return StreamBuilder<QuerySnapshot>(
                stream: DatabaseMethods().getClassesStream(),
                builder: (context, classSnap) {
                  // Map: docId -> ClassName
                  final idToName = <String, String>{
                    for (final c in classSnap.data?.docs ?? [])
                      c.id: ((c.data() as Map<String, dynamic>)['ClassName']
                              as String? ??
                          ''),
                  };
                  final filterName = _selectedClass != null
                      ? (idToName[_selectedClass] ?? '')
                      : null;

                  final users = snapshot.data!.docs.where((u) {
                    final uData = u.data();
                    final name = (uData['Name'] as String? ?? '').toLowerCase();
                    final cls = (uData['Class'] as String? ?? '');
                    final voted = ((uData['Voted'] ?? 0) as int) >= 2;
                    final matchName = name.contains(_searchQuery);
                    final matchClass = filterName == null ||
                        cls.toLowerCase() == filterName.toLowerCase();
                    final matchStatus = _selectedStatus == null ||
                        (_selectedStatus == 'voted' && voted) ||
                        (_selectedStatus == 'pending' && !voted);
                    return matchName && matchClass && matchStatus;
                  }).toList();

                  if (users.isEmpty) {
                    final parts = [
                      if (_searchQuery.isNotEmpty) '"$_searchQuery"',
                      if (filterName != null && filterName.isNotEmpty)
                        filterName,
                      if (_selectedStatus != null)
                        _selectedStatus == 'voted' ? 'Voted' : 'Pending',
                    ];
                    return _emptyState(
                        Icons.search_off_rounded,
                        'No users found',
                        parts.isEmpty ? '' : parts.join(' · '));
                  }

                  return Column(
                    children: [
                      // ── Summary bar ──────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Row(
                          children: [
                            _statChip(
                              Icons.people_alt_rounded,
                              '${users.length} Total',
                              Colors.white38,
                            ),
                            const SizedBox(width: 10),
                            _statChip(
                              Icons.check_circle_rounded,
                              '${users.where((u) => ((u.data()['Voted'] ?? 0) as int) >= 2).length} Voted',
                              Colors.greenAccent,
                            ),
                            const SizedBox(width: 10),
                            _statChip(
                              Icons.radio_button_unchecked_rounded,
                              '${users.where((u) => ((u.data()['Voted'] ?? 0) as int) < 2).length} Pending',
                              Colors.white54,
                            ),
                          ],
                        ),
                      ),
                      // ── List ─────────────────────────────────────────────
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          itemCount: users.length,
                          itemBuilder: (_, index) {
                            final user = users[index].data();
                            final userId = users[index].id;
                            final voted = (user['Voted'] ?? 0) as int;
                            final hasVoted = voted >= 2;

                            return _UserRow(
                              user: user,
                              userId: userId,
                              hasVoted: hasVoted,
                              onTap: () => _viewUserDetails(userId, user),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _emptyState(IconData icon, String title, String sub) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: Colors.white12),
          const SizedBox(height: 12),
          Text(title, style: GoogleFonts.inter(color: Colors.white38)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sub,
                style: GoogleFonts.inter(color: Colors.white24, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  Widget _statChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(label,
              style: GoogleFonts.inter(
                  color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  void _viewUserDetails(String userId, Map<String, dynamic> user) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A35),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: EdgeInsets.zero,
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Color(0xFF12122A),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: _kAccent.withValues(alpha: 0.15),
                      backgroundImage: (user['Profile'] != null &&
                              (user['Profile'] as String).isNotEmpty)
                          ? NetworkImage(user['Profile'])
                          : null,
                      child: (user['Profile'] == null ||
                              (user['Profile'] as String).isEmpty)
                          ? Text(
                              (user['Name'] ?? '?')[0].toUpperCase(),
                              style: GoogleFonts.inter(
                                  color: _kAccent,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 32),
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(user['Name'] ?? 'No Name',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 18)),
                    const SizedBox(height: 4),
                    Text(user['Email'] ?? '',
                        style: GoogleFonts.inter(
                            color: Colors.white54, fontSize: 13)),
                  ],
                ),
              ),

              // Details
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    _DetailRow(
                        Icons.school_outlined, 'Class', user['Class'] ?? 'N/A'),
                    const SizedBox(height: 12),
                    _DetailRow(Icons.how_to_vote_outlined, 'Votes Cast',
                        '${user['Voted'] ?? 0}'),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style:
                        TextButton.styleFrom(foregroundColor: Colors.white54),
                    child: Text('Close', style: GoogleFonts.inter()),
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

// ── Class Manager Panel ───────────────────────────────────────────────────────
class _ClassManagerPanel extends StatefulWidget {
  @override
  State<_ClassManagerPanel> createState() => _ClassManagerPanelState();
}

class _ClassManagerPanelState extends State<_ClassManagerPanel> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);

  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _majorCtrl = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _yearCtrl.dispose();
    _majorCtrl.dispose();
    super.dispose();
  }

  Future<void> _addClass() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _adding = true);
    try {
      final code = _codeCtrl.text.trim();
      final name = _nameCtrl.text.trim();

      // ── Duplicate checks ──────────────────────────────────────────────────
      final codeExists = await DatabaseMethods().classCodeExists(code);
      if (codeExists) {
        _warn('Class Code "$code" already exists.');
        return;
      }
      final nameExists = await DatabaseMethods().classNameExists(name);
      if (nameExists) {
        _warn('Class Name "$name" already exists.');
        return;
      }

      await DatabaseMethods().addClass(
        code,
        name,
        _yearCtrl.text.trim(),
        _majorCtrl.text.trim(),
      );
      _codeCtrl.clear();
      _nameCtrl.clear();
      _yearCtrl.clear();
      _majorCtrl.clear();
      _snack('Class added!', error: false);
    } catch (e) {
      _snack('Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _editClass(DocumentSnapshot cls) async {
    final data = cls.data() as Map<String, dynamic>;
    final fKey = GlobalKey<FormState>();
    final codeC = TextEditingController(text: data['ClassCode'] ?? '');
    final nameC = TextEditingController(text: data['ClassName'] ?? '');
    final yearC = TextEditingController(text: data['AcademicYear'] ?? '');
    final majC = TextEditingController(text: data['MajorName'] ?? '');

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit Class',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Form(
          key: fKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(codeC, 'Class Code', Icons.tag_rounded,
                  action: TextInputAction.next),
              const SizedBox(height: 12),
              _field(nameC, 'Class Name', Icons.class_rounded,
                  action: TextInputAction.next),
              const SizedBox(height: 12),
              _field(yearC, 'Academic Year', Icons.calendar_today_rounded,
                  action: TextInputAction.next),
              const SizedBox(height: 12),
              _field(majC, 'Major Name', Icons.school_rounded,
                  action: TextInputAction.done),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:
                Text('Cancel', style: GoogleFonts.inter(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!fKey.currentState!.validate()) return;
              try {
                await DatabaseMethods().updateClass(
                  cls.id,
                  codeC.text.trim(),
                  nameC.text.trim(),
                  yearC.text.trim(),
                  majC.text.trim(),
                );
                if (context.mounted) Navigator.pop(context);
                _snack('Updated!', error: false);
              } catch (e) {
                _snack('Error: $e', error: true);
              }
            },
            child: Text('Save', style: GoogleFonts.inter()),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteClass(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete Class',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text('Delete this class? This cannot be undone.',
            style: GoogleFonts.inter(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child:
                Text('Cancel', style: GoogleFonts.inter(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: GoogleFonts.inter()),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await DatabaseMethods().deleteClass(id);
        _snack('Class deleted.', error: false);
      } catch (e) {
        _snack('Error: $e', error: true);
      }
    }
  }

  void _snack(String msg, {required bool error, bool isWarning = false}) {
    if (!mounted) return;
    final Color bg = isWarning
        ? Colors.orange.withValues(alpha: 0.15)
        : error
            ? Colors.red.withValues(alpha: 0.15)
            : Colors.green.withValues(alpha: 0.15);
    final Color fg = isWarning
        ? Colors.orange
        : error
            ? Colors.redAccent
            : Colors.greenAccent;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Row(
        children: [
          if (isWarning)
            const Icon(Icons.warning_amber_rounded,
                color: Colors.orange, size: 18)
          else if (error)
            const Icon(Icons.error_outline_rounded,
                color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(msg, style: GoogleFonts.inter(color: fg))),
        ],
      ),
    ));
  }

  void _warn(String msg) => _snack(msg, error: true, isWarning: true);


  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputAction action = TextInputAction.next,
  }) =>
      TextFormField(
        controller: ctrl,
        style: const TextStyle(color: Colors.white),
        textInputAction: action,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
        ),
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
      );

  Widget _addField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    TextInputAction action = TextInputAction.next,
    void Function(String)? onSubmit,
  }) =>
      TextFormField(
        controller: ctrl,
        style: const TextStyle(color: Colors.white),
        textInputAction: action,
        onFieldSubmitted: onSubmit,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(icon),
        ),
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Add form ──────────────────────────────────────────────────────────
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _kAccent.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.class_rounded,
                          color: _kAccent, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Text('Add Class',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 16),
                _addField(_codeCtrl, 'Class Code', Icons.tag_rounded,
                    action: TextInputAction.next),
                const SizedBox(height: 12),
                _addField(_nameCtrl, 'Class Name', Icons.class_rounded,
                    action: TextInputAction.next),
                const SizedBox(height: 12),
                _addField(
                    _yearCtrl, 'Academic Year', Icons.calendar_today_rounded,
                    action: TextInputAction.next),
                const SizedBox(height: 12),
                _addField(_majorCtrl, 'Major Name', Icons.school_rounded,
                    action: TextInputAction.done, onSubmit: (_) => _addClass()),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _adding ? null : _addClass,
                    icon: _adding
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                color: Colors.black, strokeWidth: 2))
                        : const Icon(Icons.add_rounded, size: 18),
                    label: Text('Add Class',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),

        Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),

        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Text('EXISTING CLASSES',
              style: GoogleFonts.inter(
                  color: Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1)),
        ),

        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: DatabaseMethods().getClassesStream(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: _kAccent));
              }
              if (!snap.hasData || snap.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.class_outlined,
                          size: 48, color: Colors.white12),
                      const SizedBox(height: 10),
                      Text('No classes yet.',
                          style: GoogleFonts.inter(color: Colors.white38)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                itemCount: snap.data!.docs.length,
                itemBuilder: (_, i) {
                  final cls = snap.data!.docs[i];
                  return _ClassRow(
                    cls: cls,
                    onEdit: () => _editClass(cls),
                    onDelete: () => _deleteClass(cls.id),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

// ── Class row card ────────────────────────────────────────────────────────────
class _ClassRow extends StatefulWidget {
  final DocumentSnapshot cls;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ClassRow({
    required this.cls,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_ClassRow> createState() => _ClassRowState();
}

class _ClassRowState extends State<_ClassRow> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.cls.data() as Map<String, dynamic>;
    final code = data['ClassCode'] ?? '';
    final name = data['ClassName'] ?? '';
    final year = data['AcademicYear'] ?? '';
    final major = data['MajorName'] ?? '';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : _kCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _hovered ? _kAccent.withValues(alpha: 0.2) : _kBorder,
          ),
        ),
        child: Row(
          children: [
            // Code badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _kAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _kAccent.withValues(alpha: 0.2)),
              ),
              child: Text(code,
                  style: GoogleFonts.inter(
                      color: _kAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),

            // Name + year + major
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize: 13)),
                  if (year.isNotEmpty)
                    Text(year,
                        style: GoogleFonts.inter(
                            color: Colors.white38, fontSize: 11)),
                  if (major.isNotEmpty)
                    Text(major,
                        style: GoogleFonts.inter(
                            color: Colors.white24, fontSize: 10)),
                ],
              ),
            ),

            IconButton(
              icon: const Icon(Icons.edit_outlined,
                  color: Color(0xFF6366F1), size: 17),
              tooltip: 'Edit',
              onPressed: widget.onEdit,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.delete_outline,
                  color: Colors.redAccent, size: 17),
              tooltip: 'Delete',
              onPressed: widget.onDelete,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }
}

// ── User row card ─────────────────────────────────────────────────────────────
class _UserRow extends StatefulWidget {
  final Map<String, dynamic> user;
  final String userId;
  final bool hasVoted;
  final VoidCallback onTap;

  const _UserRow({
    required this.user,
    required this.userId,
    required this.hasVoted,
    required this.onTap,
  });

  @override
  State<_UserRow> createState() => _UserRowState();
}

class _UserRowState extends State<_UserRow> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF1E1E40) : _kCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hovered ? _kAccent.withValues(alpha: 0.2) : _kBorder,
            ),
          ),
          child: Row(
            children: [
              // Avatar
              CircleAvatar(
                radius: 22,
                backgroundColor: _kAccent.withValues(alpha: 0.12),
                backgroundImage: (user['Profile'] != null &&
                        (user['Profile'] as String).isNotEmpty)
                    ? NetworkImage(user['Profile'])
                    : null,
                child: (user['Profile'] == null ||
                        (user['Profile'] as String).isEmpty)
                    ? Text(
                        (user['Name'] ?? '?')[0].toUpperCase(),
                        style: GoogleFonts.inter(
                            color: _kAccent,
                            fontWeight: FontWeight.w700,
                            fontSize: 16),
                      )
                    : null,
              ),
              const SizedBox(width: 12),

              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user['Name'] ?? 'No Name',
                        style: GoogleFonts.inter(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(user['Email'] ?? '',
                        style: GoogleFonts.inter(
                            color: Colors.white38, fontSize: 11)),
                    if (user['Class'] != null) ...[
                      const SizedBox(height: 2),
                      Text(user['Class'],
                          style: GoogleFonts.inter(
                              color: Colors.white24, fontSize: 10)),
                    ],
                  ],
                ),
              ),

              // Voted badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.hasVoted
                      ? Colors.green.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: widget.hasVoted
                        ? Colors.green.withValues(alpha: 0.3)
                        : Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.hasVoted
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 11,
                      color:
                          widget.hasVoted ? Colors.greenAccent : Colors.white38,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.hasVoted ? 'Voted' : 'Pending',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: widget.hasVoted
                              ? Colors.greenAccent
                              : Colors.white38),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded,
                  color: Colors.white24, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Detail row ────────────────────────────────────────────────────────────────
class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white38, size: 18),
        const SizedBox(width: 10),
        Text('$label: ',
            style: GoogleFonts.inter(color: Colors.white54, fontSize: 13)),
        Expanded(
          child: Text(value,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }
}
