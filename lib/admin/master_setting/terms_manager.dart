import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ucstt_voting/services/database.dart';

// ── Data model ────────────────────────────────────────────────────────────────

class _Section {
  final TextEditingController title;
  final TextEditingController content;

  _Section({String titleText = '', String contentText = ''})
      : title   = TextEditingController(text: titleText),
        content = TextEditingController(text: contentText);

  void dispose() {
    title.dispose();
    content.dispose();
  }

  Map<String, String> toMap() => {
        'title':   title.text.trim(),
        'content': content.text.trim(),
      };
}

// ── Widget ────────────────────────────────────────────────────────────────────

class TermsManager extends StatefulWidget {
  const TermsManager({super.key});

  @override
  State<TermsManager> createState() => _TermsManagerState();
}

class _TermsManagerState extends State<TermsManager> {
  static const _kAccent = Color(0xFFF59E0B);
  static const _kBg     = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF2A2A50);

  final _header1Ctrl = TextEditingController();
  final _header2Ctrl = TextEditingController();
  final List<_Section> _sections = [];
  final _scrollController = ScrollController();

  bool _loading = true;
  bool _saving  = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _header1Ctrl.dispose();
    _header2Ctrl.dispose();
    for (final s in _sections) {
      s.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    final data = await DatabaseMethods().getTermsAndConditions();
    for (final s in _sections) {
      s.dispose();
    }
    _sections.clear();

    _header1Ctrl.text = (data['header1'] as String?) ?? '';
    _header2Ctrl.text = (data['header2'] as String?) ?? '';

    final rawSections =
        (data['sections'] as List<dynamic>?)?.cast<Map<String, String>>() ?? [];
    for (final map in rawSections) {
      _sections.add(_Section(
        titleText:   map['title']   ?? '',
        contentText: map['content'] ?? '',
      ));
    }
    if (mounted) setState(() => _loading = false);
  }

  void _addSection() {
    setState(() => _sections.add(_Section()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 300,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    });
  }

  void _removeSection(int index) {
    setState(() {
      _sections[index].dispose();
      _sections.removeAt(index);
    });
  }

  Future<void> _save() async {
    if (_header1Ctrl.text.trim().isEmpty) {
      _snack('Header 1 cannot be empty.', isError: true);
      return;
    }
    if (_header2Ctrl.text.trim().isEmpty) {
      _snack('Header 2 cannot be empty.', isError: true);
      return;
    }
    for (int i = 0; i < _sections.length; i++) {
      if (_sections[i].title.text.trim().isEmpty) {
        _snack('Section ${i + 1}: Title cannot be empty.', isError: true);
        return;
      }
      if (_sections[i].content.text.trim().isEmpty) {
        _snack('Section ${i + 1}: Content cannot be empty.', isError: true);
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await DatabaseMethods().saveTermsAndConditions(
        header1:  _header1Ctrl.text.trim(),
        header2:  _header2Ctrl.text.trim(),
        sections: _sections.map((s) => s.toMap()).toList(),
      );
      if (mounted) {
        setState(() => _saving = false);
        _snack('Saved successfully!');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('Failed to save: $e', isError: true);
      }
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.inter(color: Colors.white)),
      backgroundColor: isError ? Colors.redAccent : const Color(0xFF2E7D32),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }

    return Stack(
      children: [
        // ── Main scrollable content ───────────────────────────────────────────
        SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Page title
              Text(
                'Terms & Conditions',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Set the banner headers and add content sections. '
                'Drag sections to reorder them.',
                style:
                    GoogleFonts.inter(color: Colors.white54, fontSize: 14),
              ),

              const SizedBox(height: 28),

              // ── Banner Header Card ──────────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _kBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Card header
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.03),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(14)),
                        border: const Border(
                            bottom: BorderSide(color: _kBorder)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: _kAccent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.title_rounded,
                                color: _kAccent, size: 16),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Banner Headers',
                            style: GoogleFonts.inter(
                              color: Colors.white70,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '(shown at the top of Terms & Conditions)',
                            style: GoogleFonts.inter(
                                color: Colors.white30, fontSize: 12),
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header 1
                          _fieldLabel('Header 1', hint: 'e.g. UCSTT 2027-2028'),
                          const SizedBox(height: 6),
                          _inputField(
                            controller: _header1Ctrl,
                            hintText: 'e.g. UCSTT 2027-2028',
                          ),

                          const SizedBox(height: 14),

                          // Header 2
                          _fieldLabel('Header 2',
                              hint: 'e.g. King & Queen Selection Voting'),
                          const SizedBox(height: 6),
                          _inputField(
                            controller: _header2Ctrl,
                            hintText:
                                'e.g. King & Queen Selection Voting',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // ── Section heading ─────────────────────────────────────────────
              Row(
                children: [
                  Text(
                    'Sections',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _kAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_sections.length}',
                      style: GoogleFonts.inter(
                          color: _kAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Section cards ───────────────────────────────────────────────
              if (_sections.isEmpty)
                _emptyPlaceholder()
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _sections.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final item = _sections.removeAt(oldIndex);
                      _sections.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    return _SectionCard(
                      key: ValueKey(_sections[index]),
                      index: index,
                      section: _sections[index],
                      accentColor: _kAccent,
                      bgColor: _kBg,
                      borderColor: _kBorder,
                      onDelete: () => _removeSection(index),
                    );
                  },
                ),
            ],
          ),
        ),

        // ── Fixed bottom action bar ───────────────────────────────────────────
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF0D0D1A),
              border: Border(
                  top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.07))),
            ),
            child: Row(
              children: [
                // + Add Section
                OutlinedButton.icon(
                  onPressed: _saving ? null : _addSection,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text('Add Section',
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kAccent,
                    side: BorderSide(
                        color: _kAccent.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),

                const Spacer(),

                // Reset
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _fetch,
                    icon:
                        const Icon(Icons.refresh_rounded, size: 16),
                    label: Text('Reset',
                        style: GoogleFonts.inter(fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white60,
                      side: BorderSide(
                          color:
                              Colors.white.withValues(alpha: 0.15)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),

                // Save
                ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black),
                        )
                      : const Icon(Icons.save_rounded, size: 16),
                  label: Text(
                    _saving ? 'Saving…' : 'Save',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 28, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  Widget _fieldLabel(String label, {String hint = ''}) => Text(
        label,
        style: GoogleFonts.inter(
            color: Colors.white38,
            fontSize: 11,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w600),
      );

  Widget _inputField({
    required TextEditingController controller,
    required String hintText,
    int minLines = 1,
  }) =>
      TextField(
        controller: controller,
        minLines: minLines,
        maxLines: minLines == 1 ? 1 : null,
        style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle:
              GoogleFonts.inter(color: Colors.white24, fontSize: 14),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.04),
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide:
                BorderSide(color: Colors.white.withValues(alpha: 0.1)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide:
                BorderSide(color: Colors.white.withValues(alpha: 0.1)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
                color: _kAccent.withValues(alpha: 0.6)),
          ),
        ),
        cursorColor: _kAccent,
      );

  Widget _emptyPlaceholder() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 60),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Column(
          children: [
            Icon(Icons.post_add_rounded,
                size: 48,
                color: Colors.white.withValues(alpha: 0.15)),
            const SizedBox(height: 14),
            Text(
              'No sections yet.',
              style: GoogleFonts.inter(
                  color: Colors.white30,
                  fontSize: 15,
                  fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            Text(
              'Click "+ Add Section" below to get started.',
              style:
                  GoogleFonts.inter(color: Colors.white24, fontSize: 13),
            ),
          ],
        ),
      );
}

// ── Section card ──────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final int index;
  final _Section section;
  final Color accentColor;
  final Color bgColor;
  final Color borderColor;
  final VoidCallback onDelete;

  const _SectionCard({
    super.key,
    required this.index,
    required this.section,
    required this.accentColor,
    required this.bgColor,
    required this.borderColor,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card header
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(14)),
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                const Icon(Icons.drag_indicator_rounded,
                    color: Colors.white24, size: 18),
                const SizedBox(width: 8),
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: GoogleFonts.inter(
                        color: accentColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Section ${index + 1}',
                  style: GoogleFonts.inter(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: Colors.redAccent, size: 18),
                  tooltip: 'Remove section',
                  splashRadius: 18,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text('Title',
                    style: GoogleFonts.inter(
                        color: Colors.white38,
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: section.title,
                  style: GoogleFonts.inter(
                      color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'e.g. Introduction',
                    hintStyle: GoogleFonts.inter(
                        color: Colors.white24, fontSize: 14),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.04),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: accentColor.withValues(alpha: 0.6)),
                    ),
                  ),
                  cursorColor: accentColor,
                ),

                const SizedBox(height: 14),

                // Content
                Text('Content',
                    style: GoogleFonts.inter(
                        color: Colors.white38,
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: section.content,
                  maxLines: null,
                  minLines: 4,
                  style: GoogleFonts.inter(
                      color: Colors.white, fontSize: 14, height: 1.6),
                  decoration: InputDecoration(
                    hintText: 'Enter the section content…',
                    hintStyle: GoogleFonts.inter(
                        color: Colors.white24, fontSize: 14),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.04),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: accentColor.withValues(alpha: 0.6)),
                    ),
                  ),
                  cursorColor: accentColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
