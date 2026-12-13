import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:ucstt_voting/services/database.dart';

/// Combined Secret Code Manager — replaces the two separate screens.
/// Top section: stats + generate form.
/// Bottom section: filter chips + live code list.
class SecretCodeManager extends StatefulWidget {
  const SecretCodeManager({super.key});

  @override
  State<SecretCodeManager> createState() => _SecretCodeManagerState();
}

class _SecretCodeManagerState extends State<SecretCodeManager> {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const _kBg = Color(0xFF0D0D1A);
  static const _kCard = Color(0xFF1A1A35);
  static const _kAccent = Color(0xFFF59E0B);

  // ── Generate form ──────────────────────────────────────────────────────────
  final _numCtrl = TextEditingController();
  bool _generating = false;
  String? _genResult;

  // ── Filter & search ────────────────────────────────────────────────────────
  /// null = All
  String? _filterStatus;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // ── Stats ──────────────────────────────────────────────────────────────────
  int _total = 0, _pending = 0, _done = 0, _voted = 0;

  // ── Bulk action busy flag ─────────────────────────────────────────────────
  bool _bulkBusy = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _numCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Stats (server-side count aggregations — avoids downloading all docs) ───
  Future<void> _loadStats() async {
    try {
      final col = FirebaseFirestore.instance.collection('GenerateCode');
      final results = await Future.wait([
        col.count().get(),
        col.where('Status', isEqualTo: 'Pending').count().get(),
        col.where('Status', isEqualTo: 'Done').count().get(),
        col.where('Status', isEqualTo: 'Voted').count().get(),
      ]);
      if (mounted) {
        setState(() {
          _total = results[0].count ?? 0;
          _pending = results[1].count ?? 0;
          _done = results[2].count ?? 0;
          _voted = results[3].count ?? 0;
        });
      }
    } catch (_) {}
  }

  // ── Generate ───────────────────────────────────────────────────────────────
  Future<void> _generate() async {
    final count = int.tryParse(_numCtrl.text.trim());
    if (count == null || count <= 0) {
      _snack('Enter a valid positive number.', isError: true);
      return;
    }
    if (count > 2000) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Large Batch',
              style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.w700)),
          content: Text('Generating $count codes may take a moment. Continue?',
              style: GoogleFonts.inter(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Continue', style: GoogleFonts.inter()),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() {
      _generating = true;
      _genResult = null;
    });
    try {
      await DatabaseMethods().generateSecretCodes(count);
      _numCtrl.clear();
      setState(() => _genResult = '$count codes generated successfully!');
      _snack('$count codes generated!');
      await _loadStats();
    } catch (e) {
      _snack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  // ── Generate PDF ──────────────────────────────────────────────────────────────
  /// [statusFilter] = null → All codes; 'Pending'|'Done'|'Voted' → filter
  Future<void> _printCodes({String? statusFilter}) async {
    try {
      // ── Fetch docs ──────────────────────────────────────────────────────────
      final col = FirebaseFirestore.instance.collection('GenerateCode');
      final isAll = statusFilter == null || statusFilter == 'All';
      final snap = isAll
          ? await col.get()
          : await col.where('Status', isEqualTo: statusFilter).get();

      if (snap.docs.isEmpty) {
        _snack('No ${!isAll ? "$statusFilter " : ""}codes to export.',
            isError: true);
        return;
      }

      // ── Build PDF ────────────────────────────────────────────────────────────
      final now = DateTime.now();
      final printDate =
          '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
      final printTime =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
      final printDateTime = 'Printed: $printDate  $printTime';

      final title =
          !isAll ? 'Secret Codes - $statusFilter' : 'Secret Codes - All';
      final fileTag = isAll ? 'all' : statusFilter.toLowerCase();

      // Card dimensions (in PDF points, roughly business-card-sized)
      const cardW = 170.0;
      const cardH = 90.0;
      const cardPad = 10.0;
      const colCount = 3;

      final pdf = pw.Document();

      // Slice docs into rows of [colCount]
      final docs = snap.docs;
      final rows = <List<QueryDocumentSnapshot<Map<String, dynamic>>>>[];
      for (var i = 0; i < docs.length; i += colCount) {
        rows.add(docs.sublist(i, (i + colCount).clamp(0, docs.length)));
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => [
            // ── Header ──────────────────────────────────────────────────────
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 10),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                    bottom:
                        pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(title,
                          style: pw.TextStyle(
                              fontSize: 18,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blueGrey900)),
                      pw.SizedBox(height: 3),
                      pw.Text(
                          'Total: ${snap.docs.length} code(s)  -  $printDateTime',
                          style: const pw.TextStyle(
                              fontSize: 9, color: PdfColors.grey600)),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.amber,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                    ),
                    child: pw.Text('UCSTT VOTING',
                        style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white)),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // ── Card grid ────────────────────────────────────────────────────
            ...rows.asMap().entries.map((rowEntry) {
              final rowIdx = rowEntry.key;
              final rowDocs = rowEntry.value;

              return pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    ...rowDocs.asMap().entries.map((docEntry) {
                      final serial = rowIdx * colCount + docEntry.key + 1;
                      final doc = docEntry.value;
                      final code = doc.id;
                      final status =
                          doc.data()['Status'] as String? ?? 'Unknown';

                      // B&W-safe: use border colour only (no fill)
                      // In colour print → coloured border; B&W → dark border
                      PdfColor statusBorderColor;
                      String statusLabel;
                      switch (status) {
                        case 'Pending':
                          statusBorderColor = PdfColors.orange800;
                          statusLabel = 'PENDING';
                          break;
                        case 'Done':
                          statusBorderColor = PdfColors.green800;
                          statusLabel = 'READY TO VOTE';
                          break;
                        case 'Voted':
                          statusBorderColor = PdfColors.blue800;
                          statusLabel = 'VOTED';
                          break;
                        default:
                          statusBorderColor = PdfColors.grey700;
                          statusLabel = status.toUpperCase();
                      }

                      return pw.Container(
                        width: cardW,
                        height: cardH,
                        margin: pw.EdgeInsets.only(
                            right: docEntry.key < rowDocs.length - 1 ? 8 : 0),
                        // Solid thin black border + dashed cut guide
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          border: pw.Border.all(
                            color: PdfColors.black,
                            width: 0.5,
                            style: pw.BorderStyle.dashed,
                          ),
                          borderRadius:
                              const pw.BorderRadius.all(pw.Radius.circular(4)),
                        ),
                        child: pw.Stack(
                          children: [
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(cardPad),
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  // Top row: serial + status badge (border-only)
                                  pw.Row(
                                    mainAxisAlignment:
                                        pw.MainAxisAlignment.spaceBetween,
                                    children: [
                                      pw.Text('#$serial',
                                          style: const pw.TextStyle(
                                              fontSize: 7.5,
                                              color: PdfColors.grey600)),
                                      // Border-only badge → visible in B&W
                                      pw.Container(
                                        padding: const pw.EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 1.5),
                                        decoration: pw.BoxDecoration(
                                          border: pw.Border.all(
                                            color: statusBorderColor,
                                            width: 0.8,
                                          ),
                                          borderRadius:
                                              const pw.BorderRadius.all(
                                                  pw.Radius.circular(3)),
                                        ),
                                        child: pw.Text(statusLabel,
                                            style: pw.TextStyle(
                                                fontSize: 6,
                                                fontWeight: pw.FontWeight.bold,
                                                color: statusBorderColor)),
                                      ),
                                    ],
                                  ),
                                  pw.SizedBox(height: 5),

                                  // ── Secret code box ──────────────────────
                                  // WHITE bg + THICK BLACK border = B&W safe
                                  pw.Container(
                                    width: double.infinity,
                                    padding: const pw.EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 7),
                                    decoration: pw.BoxDecoration(
                                      color: PdfColors.white,
                                      border: pw.Border.all(
                                        color: PdfColors.black,
                                        width: 1.5,
                                      ),
                                      borderRadius: const pw.BorderRadius.all(
                                          pw.Radius.circular(3)),
                                    ),
                                    child: pw.Center(
                                      child: pw.Text(
                                        code,
                                        style: pw.TextStyle(
                                          fontSize: 16,
                                          fontWeight: pw.FontWeight.bold,
                                          color: PdfColors.black,
                                          letterSpacing: 3,
                                        ),
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 5),

                                  // Footer
                                  pw.Row(
                                    mainAxisAlignment:
                                        pw.MainAxisAlignment.spaceBetween,
                                    children: [
                                      pw.Text('SECRET VOTING CODE',
                                          style: const pw.TextStyle(
                                              fontSize: 6,
                                              color: PdfColors.grey600)),
                                      pw.Text(printDate,
                                          style: const pw.TextStyle(
                                              fontSize: 6,
                                              color: PdfColors.grey600)),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Scissors icon at cut corner
                            pw.Positioned(
                              left: 2,
                              top: 2,
                              child: pw.Text('✂',
                                  style: const pw.TextStyle(
                                      fontSize: 7, color: PdfColors.grey500)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              );
            }),
          ],
        ),
      );

      final bytes = await pdf.save();
      await Printing.sharePdf(
        bytes: bytes,
        filename:
            'secret_codes_${fileTag}_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}.pdf',
      );
    } catch (e) {
      _snack('PDF error: $e', isError: true);
    }
  }

  // ── Mark Done ──────────────────────────────────────────────────────────────
  Future<void> _markDone(String code) async {
    try {
      await DatabaseMethods().updateSecretCodeStatus(code, 'Done');
      _snack('Marked as Done.');
      await _loadStats();
    } catch (e) {
      _snack('Error: $e', isError: true);
    }
  }

  // ── Mark Done All ──────────────────────────────────────────────────────────
  Future<void> _markDoneAll() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        bool marking = false;

        return StatefulBuilder(
          builder: (_, setDialogState) {
            return AlertDialog(
              backgroundColor: _kCard,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Text('Mark All Done',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w700)),
              content: marking
                  // ── Loading state ────────────────────────────────────
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 8),
                        const CircularProgressIndicator(
                            color: Colors.greenAccent),
                        const SizedBox(height: 20),
                        Text('Marking $_pending Pending code(s) as Done…',
                            style: GoogleFonts.inter(
                                color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Please wait, this may take a moment.',
                            style: GoogleFonts.inter(
                                color: Colors.white38, fontSize: 12)),
                      ],
                    )
                  // ── Confirmation state ─────────────────────────────────
                  : Text(
                      'Mark all $_pending Pending code(s) as Done?\nThis cannot be undone.',
                      style: GoogleFonts.inter(color: Colors.white70)),
              actions: marking
                  ? []
                  : [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(color: Colors.white54)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.greenAccent,
                            foregroundColor: Colors.black),
                        onPressed: () async {
                          setDialogState(() => marking = true);
                          setState(() => _bulkBusy = true);

                          try {
                            final snap = await FirebaseFirestore.instance
                                .collection('GenerateCode')
                                .where('Status', isEqualTo: 'Pending')
                                .get();
                            final batch = FirebaseFirestore.instance.batch();
                            for (final doc in snap.docs) {
                              batch.update(doc.reference, {'Status': 'Done'});
                            }
                            await batch.commit();

                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack(
                                  '${snap.docs.length} codes marked as Done.');
                              await _loadStats();
                            }
                          } catch (e) {
                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack('Error: $e', isError: true);
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _bulkBusy = false);
                            }
                          }
                        },
                        child:
                            Text('Mark All Done', style: GoogleFonts.inter()),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  // ── Delete All Pending ─────────────────────────────────────────────────────
  Future<void> _deleteAllPending() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        bool deleting = false;

        return StatefulBuilder(
          builder: (_, setDialogState) {
            return AlertDialog(
              backgroundColor: _kCard,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Text('Delete All Pending',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w700)),
              content: deleting
                  // ── Loading state ──────────────────────────────────────
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 8),
                        const CircularProgressIndicator(
                            color: Colors.redAccent),
                        const SizedBox(height: 20),
                        Text('Deleting $_pending Pending code(s)…',
                            style: GoogleFonts.inter(
                                color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Please wait, this may take a moment.',
                            style: GoogleFonts.inter(
                                color: Colors.white38, fontSize: 12)),
                      ],
                    )
                  // ── Confirmation state ─────────────────────────────────
                  : Text(
                      'Permanently delete all $_pending Pending code(s)?\nThis cannot be undone.',
                      style: GoogleFonts.inter(color: Colors.white70)),
              actions: deleting
                  ? [] // hide buttons while loading
                  : [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(color: Colors.white54)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                            foregroundColor: Colors.white),
                        onPressed: () async {
                          // Switch dialog to loading state
                          setDialogState(() => deleting = true);
                          setState(() => _bulkBusy = true);

                          try {
                            final snap = await FirebaseFirestore.instance
                                .collection('GenerateCode')
                                .where('Status', isEqualTo: 'Pending')
                                .get();
                            final batch = FirebaseFirestore.instance.batch();
                            for (final doc in snap.docs) {
                              batch.delete(doc.reference);
                            }
                            await batch.commit();

                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack(
                                  '${snap.docs.length} Pending codes deleted.');
                              await _loadStats();
                            }
                          } catch (e) {
                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack('Error: $e', isError: true);
                            }
                          } finally {
                            if (mounted) setState(() => _bulkBusy = false);
                          }
                        },
                        child: Text('Delete All', style: GoogleFonts.inter()),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  // ── Delete All Done ────────────────────────────────────────────────────────
  Future<void> _deleteAllDone() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        bool deleting = false;

        return StatefulBuilder(
          builder: (_, setDialogState) {
            return AlertDialog(
              backgroundColor: _kCard,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Text('Delete All Done',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w700)),
              content: deleting
                  // ── Loading state ──────────────────────────────────────
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 8),
                        const CircularProgressIndicator(
                            color: Colors.greenAccent),
                        const SizedBox(height: 20),
                        Text('Deleting $_done Done code(s)…',
                            style: GoogleFonts.inter(
                                color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 4),
                        Text('Please wait, this may take a moment.',
                            style: GoogleFonts.inter(
                                color: Colors.white38, fontSize: 12)),
                      ],
                    )
                  // ── Confirmation state ─────────────────────────────────
                  : Text(
                      'Permanently delete all $_done Done code(s)?\nThis cannot be undone.',
                      style: GoogleFonts.inter(color: Colors.white70)),
              actions: deleting
                  ? []
                  : [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(color: Colors.white54)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.greenAccent,
                            foregroundColor: Colors.black),
                        onPressed: () async {
                          setDialogState(() => deleting = true);
                          setState(() => _bulkBusy = true);

                          try {
                            final snap = await FirebaseFirestore.instance
                                .collection('GenerateCode')
                                .where('Status', isEqualTo: 'Done')
                                .get();
                            final batch = FirebaseFirestore.instance.batch();
                            for (final doc in snap.docs) {
                              batch.delete(doc.reference);
                            }
                            await batch.commit();

                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack('${snap.docs.length} Done codes deleted.');
                              await _loadStats();
                            }
                          } catch (e) {
                            if (mounted) {
                              Navigator.pop(dialogCtx);
                              _snack('Error: $e', isError: true);
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _bulkBusy = false);
                            }
                          }
                        },
                        child: Text('Delete All', style: GoogleFonts.inter()),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  // ── Delete (single code) ──────────────────────────────────────────────────
  Future<void> _delete(String code, String status) async {
    // ─ Extra warning for Voted codes ─────────────────────────────────────────
    if (status == 'Voted') {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: _kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.orangeAccent, size: 22),
              const SizedBox(width: 10),
              Text('Voted Code Warning',
                  style: GoogleFonts.inter(
                      color: Colors.orangeAccent, fontWeight: FontWeight.w700)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: Colors.orange.withValues(alpha: 0.25)),
                ),
                child: Text(
                  'This code has already been used for voting.\n'
                  'Deleting it will permanently remove the voting record.',
                  style: GoogleFonts.inter(
                      color: Colors.orangeAccent, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              Text('Code: $code',
                  style:
                      GoogleFonts.inter(color: Colors.white54, fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: Text('Delete Anyway', style: GoogleFonts.inter()),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    } else {
      // ─ Normal confirmation for non-Voted codes ────────────────────────────
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: _kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Code',
              style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.w700)),
          content: Text('Delete "$code"? This cannot be undone.',
              style: GoogleFonts.inter(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text('Cancel',
                  style: GoogleFonts.inter(color: Colors.white54)),
            ),
            ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child:
                  Text('Delete', style: GoogleFonts.inter(color: Colors.white)),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    try {
      await DatabaseMethods().deleteSecretCode(code);
      _snack('Code deleted.');
      await _loadStats();
    } catch (e) {
      _snack('Error: $e', isError: true);
    }
  }

  // ── Snack ──────────────────────────────────────────────────────────────────
  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: isError
          ? Colors.red.withValues(alpha: 0.15)
          : Colors.green.withValues(alpha: 0.15),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Text(msg,
          style: GoogleFonts.inter(
              color: isError ? Colors.redAccent : Colors.greenAccent)),
    ));
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kBg,
      child: Row(
        children: [
          // ── Left: Generate panel ─────────────────────────────────────────
          SizedBox(
            width: 320,
            child: Container(
              color: const Color(0xFF12122A),
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle(
                      'Generate Codes', Icons.generating_tokens_rounded),
                  const SizedBox(height: 20),

                  // Stats grid
                  _statsGrid(),
                  const SizedBox(height: 24),

                  // Input
                  Text('How many codes?',
                      style: GoogleFonts.inter(
                          color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _numCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    onSubmitted: (_) => _generating ? null : _generate(),
                    decoration: const InputDecoration(
                      hintText: 'e.g. 600',
                      prefixIcon: Icon(Icons.tag_rounded,
                          color: Colors.white38, size: 18),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Generate button
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _generating ? null : _generate,
                      icon: _generating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.black))
                          : const Icon(Icons.bolt_rounded, size: 18),
                      label: Text(_generating ? 'Generating…' : 'Generate',
                          style:
                              GoogleFonts.inter(fontWeight: FontWeight.w600)),
                    ),
                  ),

                  if (_genResult != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: Colors.green.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline_rounded,
                              color: Colors.greenAccent, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_genResult!,
                                style: GoogleFonts.inter(
                                    color: Colors.greenAccent, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ── Right: Code list ─────────────────────────────────────────────
          Expanded(
            child: Column(
              children: [
                // Filter bar
                _filterBar(),
                // Bulk actions bar
                _bulkActionsBar(),
                // List
                Expanded(child: _codeList()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats grid (2×2) ──────────────────────────────────────────────────────
  Widget _statsGrid() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.0,
      children: [
        _statChip('Total', _total, Colors.white54, Icons.vpn_key_rounded),
        _statChip('Pending', _pending, Colors.orangeAccent,
            Icons.hourglass_empty_rounded),
        _statChip('Done', _done, Colors.greenAccent,
            Icons.check_circle_outline_rounded),
        _statChip('Voted', _voted, const Color(0xFF60A5FA),
            Icons.how_to_vote_rounded),
      ],
    );
  }

  Widget _statChip(String label, int value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(value.toString(),
                  style: GoogleFonts.inter(
                      color: color, fontSize: 18, fontWeight: FontWeight.w700)),
              Text(label,
                  style:
                      GoogleFonts.inter(color: Colors.white38, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  // ── Filter bar ─────────────────────────────────────────────────────────────
  Widget _filterBar() {
    const statuses = [null, 'Pending', 'Done', 'Voted'];
    const labels = ['All', 'Pending', 'Done', 'Voted'];
    const colors = [
      Colors.white54,
      Colors.orangeAccent,
      Colors.greenAccent,
      Color(0xFF60A5FA),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: _kCard,
        border: Border(
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: Row(
        children: [
          // Status filter chips
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < statuses.length; i++)
                  _FilterChip(
                    label: labels[i],
                    count: i == 0
                        ? _total
                        : i == 1
                            ? _pending
                            : i == 2
                                ? _done
                                : _voted,
                    color: colors[i],
                    isSelected: _filterStatus == statuses[i],
                    onTap: () => setState(() => _filterStatus = statuses[i]),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Search box
          SizedBox(
            width: 220,
            height: 38,
            child: TextField(
              controller: _searchCtrl,
              style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search code…',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: Colors.white38, size: 16),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded,
                            color: Colors.white38, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Code list ──────────────────────────────────────────────────────────────
  Widget _codeList() {
    Stream<QuerySnapshot> stream = DatabaseMethods().getSecretCodeSnapshot();
    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: _kAccent));
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.vpn_key_off_rounded,
                    color: Colors.white24, size: 48),
                const SizedBox(height: 12),
                Text('No codes yet. Generate some!',
                    style: GoogleFonts.inter(color: Colors.white38)),
              ],
            ),
          );
        }

        // Apply filter + search
        var docs = snapshot.data!.docs.where((d) {
          final data = d.data() as Map<String, dynamic>;
          final status = data['Status'] as String? ?? '';
          final code = d.id.toLowerCase();
          if (_filterStatus != null && status != _filterStatus) return false;
          if (_searchQuery.isNotEmpty && !code.contains(_searchQuery)) {
            return false;
          }
          return true;
        }).toList();

        if (docs.isEmpty) {
          return Center(
            child: Text('No codes match the current filter.',
                style: GoogleFonts.inter(color: Colors.white38)),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          itemBuilder: (_, i) {
            final data = docs[i].data() as Map<String, dynamic>;
            final code = docs[i].id;
            final status = data['Status'] as String? ?? 'Unknown';
            final ts = data['CreatedAt'] as Timestamp?;
            final date = ts != null
                ? '${ts.toDate().day}/${ts.toDate().month}/${ts.toDate().year}'
                : '—';
            return _CodeRow(
              code: code,
              status: status,
              date: date,
              onMarkDone: status == 'Pending' ? () => _markDone(code) : null,
              onDelete: () => _delete(code, status),
            );
          },
        );
      },
    );
  }

  Widget _sectionTitle(String text, IconData icon) => Row(
        children: [
          Icon(icon, color: _kAccent, size: 20),
          const SizedBox(width: 10),
          Text(text,
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
        ],
      );

  // ── Bulk actions bar ───────────────────────────────────────────────────────
  Widget _bulkActionsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF12122A),
        border: Border(
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: Row(
        children: [
          Text('Bulk Actions',
              style: GoogleFonts.inter(
                  color: Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1)),
          const SizedBox(width: 16),

          // Mark Done All
          _bulkBtn(
            label: 'Mark Done All',
            icon: Icons.check_circle_outline_rounded,
            color: Colors.greenAccent,
            onPressed: (_bulkBusy || _pending == 0) ? null : _markDoneAll,
            tooltip: _pending == 0
                ? 'No Pending codes'
                : 'Mark all $_pending Pending codes as Done',
          ),
          const SizedBox(width: 8),

          // Delete All Pending
          _bulkBtn(
            label: 'Delete All Pending',
            icon: Icons.delete_sweep_rounded,
            color: Colors.redAccent,
            onPressed: (_bulkBusy || _pending == 0) ? null : _deleteAllPending,
            tooltip: _pending == 0
                ? 'No Pending codes'
                : 'Delete all $_pending Pending codes',
          ),
          const SizedBox(width: 8),

          // Delete All Done
          _bulkBtn(
            label: 'Delete All Done',
            icon: Icons.delete_forever_rounded,
            color: Colors.greenAccent,
            onPressed: (_bulkBusy || _done == 0) ? null : _deleteAllDone,
            tooltip:
                _done == 0 ? 'No Done codes' : 'Delete all $_done Done codes',
          ),
          const SizedBox(width: 8),

          // Generate PDF ─ dropdown by status
          _pdfMenuButton(),

          if (_bulkBusy) ...[
            const SizedBox(width: 12),
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: _kAccent),
            ),
          ],
        ],
      ),
    );
  }

  // ── PDF popup menu ─────────────────────────────────────────────────────────
  Widget _pdfMenuButton() {
    const items = [
      (
        label: 'All Codes',
        status: 'All',
        icon: Icons.vpn_key_rounded,
        color: Colors.white60
      ),
      (
        label: 'Pending Only',
        status: 'Pending',
        icon: Icons.hourglass_empty_rounded,
        color: Colors.orangeAccent
      ),
      (
        label: 'Done Only',
        status: 'Done',
        icon: Icons.check_circle_outline_rounded,
        color: Colors.greenAccent
      ),
      (
        label: 'Voted Only',
        status: 'Voted',
        icon: Icons.how_to_vote_rounded,
        color: Color(0xFF60A5FA)
      ),
    ];

    return PopupMenuButton<String>(
      enabled: !_bulkBusy,
      tooltip: 'Generate PDF',
      color: const Color(0xFF1A1A35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      offset: const Offset(0, -190),
      onSelected: (status) => _printCodes(statusFilter: status),
      itemBuilder: (_) => items.map((item) {
        return PopupMenuItem<String>(
          value: item.status,
          child: Row(
            children: [
              Icon(item.icon, color: item.color, size: 15),
              const SizedBox(width: 10),
              Text(item.label,
                  style: GoogleFonts.inter(
                      color: item.color,
                      fontSize: 13,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        );
      }).toList(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: _bulkBusy
              ? Colors.white.withValues(alpha: 0.03)
              : Colors.white60.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _bulkBusy
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.white60.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_as_pdf_rounded,
                size: 14, color: _bulkBusy ? Colors.white24 : Colors.white60),
            const SizedBox(width: 6),
            Text('Generate PDF',
                style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _bulkBusy ? Colors.white24 : Colors.white60)),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_up_rounded,
                size: 16, color: _bulkBusy ? Colors.white24 : Colors.white38),
          ],
        ),
      ),
    );
  }

  Widget _bulkBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
    required String tooltip,
  }) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: enabled
                ? color.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled
                  ? color.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: enabled ? color : Colors.white24),
              const SizedBox(width: 6),
              Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: enabled ? color : Colors.white24)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Filter chip ───────────────────────────────────────────────────────────────
class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color:
              isSelected ? color.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? color.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? color : Colors.white54,
                )),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(count.toString(),
                  style: GoogleFonts.inter(
                      fontSize: 11, color: color, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Code row ──────────────────────────────────────────────────────────────────
class _CodeRow extends StatefulWidget {
  final String code;
  final String status;
  final String date;
  final VoidCallback? onMarkDone;
  final VoidCallback onDelete;

  const _CodeRow({
    required this.code,
    required this.status,
    required this.date,
    required this.onMarkDone,
    required this.onDelete,
  });

  @override
  State<_CodeRow> createState() => _CodeRowState();
}

class _CodeRowState extends State<_CodeRow> {
  static const _kCard = Color(0xFF1A1A35);
  static const _kBorder = Color(0xFF252550);
  bool _hovered = false;

  Color get _statusColor {
    switch (widget.status) {
      case 'Pending':
        return Colors.orangeAccent;
      case 'Done':
        return Colors.greenAccent;
      case 'Voted':
        return const Color(0xFF60A5FA);
      default:
        return Colors.white38;
    }
  }

  IconData get _statusIcon {
    switch (widget.status) {
      case 'Pending':
        return Icons.hourglass_empty_rounded;
      case 'Done':
        return Icons.check_circle_outline_rounded;
      case 'Voted':
        return Icons.how_to_vote_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF1E1E40) : _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: _hovered ? Colors.white.withValues(alpha: 0.1) : _kBorder),
        ),
        child: Row(
          children: [
            // Code + date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.code,
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5)),
                  const SizedBox(height: 3),
                  Text('Generated: ${widget.date}',
                      style: GoogleFonts.inter(
                          color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),

            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _statusColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_statusIcon, color: _statusColor, size: 13),
                  const SizedBox(width: 5),
                  Text(widget.status,
                      style: GoogleFonts.inter(
                          color: _statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),

            const SizedBox(width: 12),

            // Actions
            if (widget.onMarkDone != null)
              TextButton(
                onPressed: widget.onMarkDone,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.greenAccent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text('Mark Done',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600)),
              ),

            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: Colors.redAccent, size: 18),
              tooltip: 'Delete',
              onPressed: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
