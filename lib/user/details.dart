import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ucstt_voting/services/database.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/services/sync_service.dart';

class Details extends StatefulWidget {
  final String categoryId, selectionId, image, name, details, code;

  const Details({
    super.key,
    required this.categoryId,
    required this.selectionId,
    required this.image,
    required this.name,
    required this.details,
    required this.code,
  });

  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  String? userId;
  bool isProcessing       = false;
  bool isClose            = false;
  int  _maxVotesPerCat    = 1;   // 1 for one_round, 2 for two_round
  bool _isRound2Open      = false; // round2Status == 'open'
  bool _isRound2BothMode  = false; // round2ScoringMode == 'both'
  StreamSubscription<bool>?            _closeVoteSub;
  StreamSubscription<DocumentSnapshot>? _cfgSub;

  @override
  void initState() {
    super.initState();
    loadUserId();
    // Subscribe to live voting status — reacts instantly when admin toggles.
    _closeVoteSub = DatabaseMethods().getCloseVoteStatusStream().listen((closed) {
      if (mounted) setState(() => isClose = closed);
    });
    // Subscribe to event config to track max votes + Round 2 mode.
    _cfgSub = DatabaseMethods().getEventConfigStream().listen((snap) {
      if (!mounted) return;
      final data = (snap.data() as Map<String, dynamic>?) ?? {};
      final isTwoRound  = (data['eventType']          as String?) == 'two_round';
      final r2Status    = (data['round2Status']        as String?) ?? 'pending';
      final r2Mode      = (data['round2ScoringMode']   as String?) ?? 'judges_only';
      setState(() {
        _maxVotesPerCat   = isTwoRound ? 2 : 1;
        _isRound2Open     = r2Status == 'open';
        _isRound2BothMode = r2Mode   == 'both';
      });
    });
  }

  @override
  void dispose() {
    _closeVoteSub?.cancel();
    _cfgSub?.cancel();
    super.dispose();
  }

  Future<void> loadUserId() async {
    userId = await SharedPreferenceHelper().getUserId();
    if (mounted) {
      setState(() {});
    }
  }

  Future<bool> showSecretCodeDialog(
      BuildContext context, TextEditingController controller) async {
    final formKey = GlobalKey<FormState>();
    bool isValid  = false;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Container(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Icon header strip ─────────────────────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 28),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.08),
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.vpn_key_rounded,
                          color: cs.primary, size: 28),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Enter Secret Code',
                      style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your code is required to cast a vote.',
                      style: tt.bodySmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Input area ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                child: Form(
                  key: formKey,
                  child: TextFormField(
                    controller: controller,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: tt.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                      color: cs.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. ABC-12345',
                      hintStyle: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.3),
                        letterSpacing: 1,
                        fontWeight: FontWeight.w400,
                      ),
                      prefixIcon: Icon(Icons.lock_outline_rounded,
                          color: cs.primary.withValues(alpha: 0.7), size: 20),
                      filled: true,
                      fillColor:
                          cs.primary.withValues(alpha: 0.05),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: cs.outline.withValues(alpha: 0.4)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: cs.outline.withValues(alpha: 0.4)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: cs.primary, width: 1.5),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: cs.error),
                      ),
                      focusedErrorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: cs.error, width: 1.5),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Secret code cannot be empty.';
                      }
                      return null;
                    },
                  ),
                ),
              ),

              // ── Actions ───────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Row(
                  children: [
                    // Cancel
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              cs.onSurface.withValues(alpha: 0.7),
                          side: BorderSide(
                              color:
                                  cs.outline.withValues(alpha: 0.4)),
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Cancel',
                            style: TextStyle(fontWeight: FontWeight.w500)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Submit
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          if (formKey.currentState!.validate()) {
                            isValid = true;
                            Navigator.of(ctx).pop();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: cs.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Submit',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return isValid;
  }


  Future<({String categoryCode, String localImage})> _resolveLocalCacheMeta() async {
    String localImage = widget.image;
    String categoryCode = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      final catsJson = prefs.getString(SyncService.keyCategories);
      if (catsJson != null) {
        final cats = (jsonDecode(catsJson) as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final catMatch = cats.firstWhere(
          (c) => c['Id'] == widget.categoryId,
          orElse: () => {},
        );
        if (catMatch.isNotEmpty) {
          categoryCode = (catMatch['Code'] as String?) ?? '';
        }
      }
      final selJson = prefs.getString(
        '${SyncService.keySelectionsPrefix}${widget.categoryId}',
      );
      if (selJson != null) {
        final sels = (jsonDecode(selJson) as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final match = sels.firstWhere(
          (s) => s['Id'] == widget.selectionId,
          orElse: () => {},
        );
        if (match.isNotEmpty && (match['Image'] ?? '').isNotEmpty) {
          localImage = match['Image'] as String;
        }
      }
    } catch (_) {}
    return (categoryCode: categoryCode, localImage: localImage);
  }

  void _showSnack(String message, {bool isError = true, Duration? duration}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            color: isError ? Colors.redAccent : Colors.green,
            fontSize: 16,
          ),
        ),
        duration: duration ?? const Duration(seconds: 3),
      ),
    );
  }

  Future<void> processVote(String secretCode) async {
    final trimmedCode = secretCode.trim();
    if (userId == null || userId!.isEmpty) {
      _showSnack('Please sign in before voting.');
      return;
    }

    setState(() => isProcessing = true);
    try {
      final db = DatabaseMethods();
      final isRound2Vote = _isRound2Open && _isRound2BothMode;

      // ── 1. Check per-round eligibility BEFORE redeeming the secret code ──
      if (isRound2Vote) {
        final alreadyR2 =
            await db.hasAlreadyVotedRound2(userId!, widget.categoryId);
        if (alreadyR2) {
          _showSnack(
            'You have already cast your Round 2 vote in this category.',
            duration: const Duration(seconds: 2),
          );
          return;
        }
      } else {
        final voteCount =
            await db.getVoteCountForCategory(userId!, widget.categoryId);
        if (voteCount >= _maxVotesPerCat) {
          final msg = _maxVotesPerCat > 1
              ? 'You have used all $_maxVotesPerCat votes for this category.'
              : 'This category has already been voted. Please try another.';
          _showSnack(msg, duration: const Duration(seconds: 2));
          return;
        }

        final votedIds =
            await db.getVotedSelectionIds(userId!, widget.categoryId);
        if (votedIds.contains(widget.selectionId)) {
          _showSnack(
            'You have already voted for this selection in this category.',
            duration: const Duration(seconds: 2),
          );
          return;
        }
      }

      // ── 2. Resolve denormalized display metadata ─────────────────────────
      final String? userName = await SharedPreferenceHelper().getUserName();
      final String? categoryName =
          await db.getCategoryNameById(widget.categoryId);

      // ── 3. Atomically validate & redeem secret code + record vote ────────
      final voteData = <String, dynamic>{
        'UserId': userId,
        'CategoryId': widget.categoryId,
        'SelectionId': widget.selectionId,
        'SecretCode': trimmedCode,
        'Round': isRound2Vote ? 2 : 1,
        'VotedAt': FieldValue.serverTimestamp(),
        'UserName': userName ?? '',
        'CategoryName': categoryName ?? '',
        'SelectionName': widget.name,
        'SelectionCode': widget.code,
      };

      if (isRound2Vote) {
        await db.commitRound2Vote(
          userId: userId!,
          secretCode: trimmedCode,
          categoryId: widget.categoryId,
          selectionId: widget.selectionId,
          voteData: voteData,
        );
      } else {
        await db.commitVote(
          userId: userId!,
          secretCode: trimmedCode,
          categoryId: widget.categoryId,
          selectionId: widget.selectionId,
          voteData: voteData,
        );
      }

      // ── 4. Update local voted-list cache ─────────────────────────────────
      final cacheMeta = await _resolveLocalCacheMeta();
      final localEntry = {
        'UserId': userId,
        'CategoryId': widget.categoryId,
        'CategoryCode': cacheMeta.categoryCode,
        'CategoryName': categoryName ?? '',
        'SelectionId': widget.selectionId,
        'SelectionName': widget.name,
        'SelectionCode': widget.code,
        'SelectionImage': cacheMeta.localImage,
        'SecretCode': trimmedCode,
        'UserName': userName ?? '',
        'VotedAt': DateTime.now().toIso8601String(),
        'Round': isRound2Vote ? 2 : 1,
      };

      if (isRound2Vote) {
        await SyncService.appendRound2VotedEntry(localEntry);
        _showSnack(
          'Your Round 2 vote was submitted successfully! 🏆',
          isError: false,
        );
      } else {
        await SyncService.appendVotedEntry(localEntry);
        _showSnack(
          'Your vote was submitted successfully!',
          isError: false,
        );
      }
    } on VoteException catch (e) {
      _showSnack(e.message);
    } catch (e) {
      _showSnack('An error occurred: $e');
    } finally {
      if (mounted) setState(() => isProcessing = false);
    }
  }

  Widget buildInfoRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("$title: ", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
        ],
      ),
    );
  }

  Widget buildVoteButton() {
    final cs = Theme.of(context).colorScheme;
    final label = isClose
        ? 'Voting Closed'
        : 'Vote';
    return ElevatedButton(
      onPressed: isProcessing || isClose
          ? null
          : () async {
              if (userId == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please Login first to vote.',
                      style: TextStyle(color: Colors.redAccent, fontSize: 18))),
                );
                return;
              }
              final controller = TextEditingController();
              if (await showSecretCodeDialog(context, controller)) {
                await processVote(controller.text.trim());
              }
            },
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        disabledBackgroundColor: cs.onSurface.withValues(alpha: 0.12),
        disabledForegroundColor: cs.onSurface.withValues(alpha: 0.38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 2,
      ),
      child: isProcessing
          ? SizedBox(
              height: 22, width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5, color: cs.onPrimary))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                const Icon(Icons.how_to_vote, size: 20),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.name,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Builder(
                builder: (context) {
                  if (widget.image.isEmpty) {
                    return Container(
                      height: 400,
                      color: cs.onSurface.withValues(alpha: 0.08),
                      child: Icon(Icons.person,
                          size: 100,
                          color: cs.onSurface.withValues(alpha: 0.3)),
                    );
                  } else if (widget.image.startsWith('http')) {
                    return Image.network(
                      widget.image,
                      width: double.infinity,
                      height: 400,
                      fit: BoxFit.cover,
                    );
                  } else {
                    return Image.file(
                      File(widget.image),
                      width: double.infinity,
                      height: 400,
                      fit: BoxFit.cover,
                    );
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(widget.name,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            buildInfoRow("Code No", widget.code),
            const Text("Information Details:",
                style:
                    TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(widget.details, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, child: buildVoteButton()),
          ],
        ),
      ),
    );
  }
}
