import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/sync_service.dart';

class TermsAndConditions extends StatefulWidget {
  const TermsAndConditions({super.key});

  @override
  State<TermsAndConditions> createState() => _TermsAndConditionsState();
}

class _TermsAndConditionsState extends State<TermsAndConditions> {
  List<Map<String, String>> _sections = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    // 1. Try local cache first (populated by SyncService)
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString(SyncService.keyTerms);
      if (raw != null) {
        final decoded     = jsonDecode(raw) as Map<String, dynamic>;
        final rawSections = decoded['sections'] as List<dynamic>? ?? [];
        if (mounted) {
          setState(() {
            _sections = rawSections
                .map((e) => {
                      'title':   (e['title']   ?? '') as String,
                      'content': (e['content'] ?? '') as String,
                    })
                .toList();
            _loading = false;
          });
        }
        return; // Cache hit — done
      }
    } catch (_) {}

    // 2. Fallback: fetch directly from Firestore
    try {
      final data = await DatabaseMethods().getTermsAndConditions();
      final rawSections = data['sections'] as List<dynamic>? ?? [];
      if (mounted) {
        setState(() {
          _sections = rawSections
              .map((e) => {
                    'title':   (e['title']   ?? '') as String,
                    'content': (e['content'] ?? '') as String,
                  })
              .toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text(
          'Terms & Conditions',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        foregroundColor: Colors.white,
        backgroundColor: cs.primary,
        centerTitle: true,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: cs.primary))
          : _sections.isEmpty
              ? _emptyState(cs, tt)
              : SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Header banner ──────────────────────────────────────
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: cs.primary.withValues(alpha: 0.2),
                              width: 1),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.gavel_rounded,
                                  color: cs.primary, size: 28),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'UCSTT',
                                    style: tt.labelSmall?.copyWith(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'King & Queen Selection Voting',
                                    style: tt.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Please read these terms carefully before using the app.',
                                    style: tt.bodySmall?.copyWith(
                                      color:
                                          cs.onSurface.withValues(alpha: 0.6),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Section cards ──────────────────────────────────────
                      ..._sections.asMap().entries.map((entry) {
                        final i = entry.key;
                        final section = entry.value;
                        final isLast = i == _sections.length - 1;

                        return Column(
                          children: [
                            _TermsSection(
                              number: (i + 1).toString().padLeft(2, '0'),
                              title: section['title'] ?? '',
                              content: section['content'] ?? '',
                              isDark: isDark,
                              cs: cs,
                              tt: tt,
                            ),
                            if (!isLast) const SizedBox(height: 12),
                          ],
                        );
                      }),

                      const SizedBox(height: 12),
                    ],
                  ),
                ),
    );
  }

  Widget _emptyState(ColorScheme cs, TextTheme tt) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.description_outlined,
              size: 64, color: cs.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 16),
          Text(
            'No Terms & Conditions yet.',
            style: tt.bodyLarge?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'The admin has not published any content.',
            style: tt.bodySmall?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.3),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section card ──────────────────────────────────────────────────────────────

class _TermsSection extends StatelessWidget {
  final String number;
  final String title;
  final String content;
  final bool isDark;
  final ColorScheme cs;
  final TextTheme tt;

  const _TermsSection({
    required this.number,
    required this.title,
    required this.content,
    required this.isDark,
    required this.cs,
    required this.tt,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.5), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  number,
                  style: tt.labelSmall?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),

          // Divider
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.4),
            ),
          ),

          // Content text
          Text(
            content,
            style: tt.bodyMedium?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.78),
              height: 1.65,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
