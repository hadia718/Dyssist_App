import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'assessment_models.dart'; // ← replace assessment_service import
import 'package:flutter/foundation.dart';
import 'writing_api_service.dart';

class ReportService {
  Future<Uint8List> generateReport({
    required String childName,
    required int? childAge,
    required ScoreResult score,
    required List<AssessmentResult> results,
    required List<AssessmentQuestion> questions,
  }) async {
    final pdf = pw.Document();

    // Category labels
    const catLabels = {
      'rhyme_detection': 'Rhyme Detection',
      'initial_sound': 'Initial Sound',
      'blending': 'Phoneme Blending',
      'segmentation': 'Phoneme Segmentation',
      'deletion': 'Phoneme Deletion',
    };

    // Risk color
    PdfColor riskColor;
    switch (score.riskLevel) {
      case 'low_risk':
        riskColor = PdfColors.green700;
        break;
      case 'at_risk':
        riskColor = PdfColors.orange700;
        break;
      default:
        riskColor = PdfColors.red700;
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // ── Header ──────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFF6366F1),
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Phonological Awareness Assessment',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Dyssist — Dyslexia Assessment Report',
                  style: const pw.TextStyle(
                    fontSize: 13,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  children: [
                    pw.Text(
                      'Child: $childName',
                      style: const pw.TextStyle(
                          fontSize: 13, color: PdfColors.white),
                    ),
                    pw.SizedBox(width: 24),
                    if (childAge != null)
                      pw.Text(
                        'Age: $childAge years',
                        style: const pw.TextStyle(
                            fontSize: 13, color: PdfColors.white),
                      ),
                    pw.SizedBox(width: 24),
                    pw.Text(
                      'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                      style: const pw.TextStyle(
                          fontSize: 13, color: PdfColors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Score summary ────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      '${score.totalScore}%',
                      style: pw.TextStyle(
                        fontSize: 36,
                        fontWeight: pw.FontWeight.bold,
                        color: riskColor,
                      ),
                    ),
                    pw.Text('Overall Score',
                        style: const pw.TextStyle(
                            fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      score.riskLabel,
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: riskColor,
                      ),
                    ),
                    pw.Text('Risk Level',
                        style: const pw.TextStyle(
                            fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      '${results.where((r) => r.isCorrect).length}/${results.length}',
                      style: pw.TextStyle(
                        fontSize: 28,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey800,
                      ),
                    ),
                    pw.Text('Correct Answers',
                        style: const pw.TextStyle(
                            fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // ── Interpretation ───────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex(
                  score.riskLevel == 'low_risk'
                      ? 'E6F9F0'
                      : score.riskLevel == 'at_risk'
                      ? 'FFF8E1'
                      : 'FDECEA'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Text(
              score.interpretation,
              style: pw.TextStyle(
                  fontSize: 13,
                  color: riskColor,
                  fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Category breakdown ───────────────────────────
          pw.Text(
            'Category Breakdown',
            style: pw.TextStyle(
                fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(1),
            },
            children: [
              // Header row
              pw.TableRow(
                decoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
                children: ['Category', 'Correct', 'Total', 'Score']
                    .map((h) => pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Text(h,
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 12)),
                ))
                    .toList(),
              ),
              // Data rows
              ...score.scoreBreakdown.entries.map((entry) {
                final cat = entry.key;
                final data = entry.value as Map<String, dynamic>;
                return pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text(catLabels[cat] ?? cat,
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('${data['correct']}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('${data['total']}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('${data['pct']}%',
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 24),

          // ── Question by question ─────────────────────────
          pw.Text(
            'Question-by-Question Review',
            style: pw.TextStyle(
                fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          ...results.asMap().entries.map((entry) {
            final i = entry.key;
            final r = entry.value;
            // Find matching question
            // Find matching question
            final matching = questions.where((q) => q.id == r.questionId).toList();
            final q = matching.isNotEmpty ? matching.first : questions[i % questions.length];

            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: r.isCorrect
                    ? PdfColor.fromHex('E6F9F0')
                    : PdfColor.fromHex('FDECEA'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    r.isCorrect ? '✓' : '✗',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: r.isCorrect
                          ? PdfColors.green700
                          : PdfColors.red700,
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Q${i + 1}: ${q.instructionText}',
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Row(children: [
                          pw.Text(
                            'Your answer: ${r.childAnswer}  |  ',
                            style: const pw.TextStyle(
                                fontSize: 10, color: PdfColors.grey700),
                          ),
                          pw.Text(
                            'Correct: ${q.correctAnswer}  |  ',
                            style: const pw.TextStyle(
                                fontSize: 10, color: PdfColors.grey700),
                          ),
                          pw.Text(
                            'Time: ${(r.responseTimeMs / 1000).toStringAsFixed(1)}s',
                            style: const pw.TextStyle(
                                fontSize: 10, color: PdfColors.grey700),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),

          pw.SizedBox(height: 24),

          // ── Footer ───────────────────────────────────────
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Text(
            'Generated by Dyssist — AI-Powered Dyslexia Assessment Platform',
            style: const pw.TextStyle(
                fontSize: 10, color: PdfColors.grey500),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    );

    return pdf.save();
  }

  /// Specialized report for the Writing Assessment module
  Future<Uint8List> generateWritingReport({
    required String childName,
    required int? childAge,
    required WritingResult result,
  }) async {
    final pdf = pw.Document();

    // Determine colors based on risk
    PdfColor riskColor;
    PdfColor riskBgColor;
    if (result.prediction == 'dyslexic') {
      riskColor = PdfColors.red700;
      riskBgColor = PdfColor.fromHex('FDECEA'); // Light red
    } else {
      riskColor = PdfColors.green700;
      riskBgColor = PdfColor.fromHex('E6F9F0'); // Light green
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // ── Header ──────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFF6366F1), // Indigo
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Handwriting Analysis Report',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Dyssist — AI Dyslexia Screening',
                  style: const pw.TextStyle(
                    fontSize: 13,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  children: [
                    pw.Text(
                      'Child: $childName',
                      style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                    ),
                    pw.SizedBox(width: 24),
                    if (childAge != null)
                      pw.Text(
                        'Age: $childAge years',
                        style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                      ),
                    pw.SizedBox(width: 24),
                    pw.Text(
                      'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                      style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Hero Results ────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      '${(result.dyslexiaProbability * 100).round()}%',
                      style: pw.TextStyle(
                        fontSize: 36,
                        fontWeight: pw.FontWeight.bold,
                        color: riskColor,
                      ),
                    ),
                    pw.Text('Dyslexia Probability',
                        style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      result.riskLevel,
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: riskColor,
                      ),
                    ),
                    pw.Text('Overall Status',
                        style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // ── Summary ─────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: riskBgColor,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Text(
              result.summary,
              style: pw.TextStyle(
                  fontSize: 13,
                  color: riskColor,
                  fontWeight: pw.FontWeight.bold,
                  lineSpacing: 1.5),
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Feature Breakdown ───────────────────────────
          pw.Text(
            'Detailed Feature Breakdown',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          ...result.features.entries.map((entry) {
            final key = entry.key;
            final value = entry.value;
            final isFlagged = result.featureFlags[key] ?? false;
            final meta = result.featureMeta[key];
            final label = meta?.label ?? key;
            final desc = isFlagged ? (meta?.highMeans ?? '') : (meta?.lowMeans ?? '');

            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: isFlagged ? PdfColor.fromHex('FDECEA') : PdfColors.white,
                border: pw.Border.all(
                  color: isFlagged ? PdfColors.red200 : PdfColors.grey300,
                ),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    isFlagged ? '⚠️' : '✅',
                    style: pw.TextStyle(fontSize: 14),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          label,
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          desc,
                          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Text(
                    isFlagged ? 'FLAGGED' : 'NORMAL',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: isFlagged ? PdfColors.red700 : PdfColors.green700,
                    ),
                  ),
                ],
              ),
            );
          }),

          pw.SizedBox(height: 24),
          pw.Divider(),
          pw.Text(
            'Generated by Dyssist — Handwriting Assessment Module',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    );

    return pdf.save();
  }

  /// Specialized report for the Quick Naming (RAN) Assessment module
  Future<Uint8List> generateRanReport({
    required String childName,
    required int? childAge,
    required dynamic result, // RanResult — dynamic to avoid circular imports
  }) async {
    final pdf = pw.Document();

    // Parse risk color from hex string (e.g. "#27AE60")
    PdfColor _hexColor(String hex) {
      try {
        return PdfColor.fromHex(hex.replaceAll('#', ''));
      } catch (_) {
        return PdfColors.grey700;
      }
    }

    final riskColor = _hexColor(result.riskColor as String);
    final normColor = _hexColor(result.normColor as String);
    final isGoodScore = (result.ranScore as int) >= 70;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // ── Header ──────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFF59E0B), // Amber for RAN
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Quick Naming (RAN) Assessment Report',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Dyssist — Rapid Automatized Naming',
                  style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                ),
                pw.SizedBox(height: 12),
                pw.Row(children: [
                  pw.Text('Child: $childName',
                      style: const pw.TextStyle(fontSize: 13, color: PdfColors.white)),
                  pw.SizedBox(width: 24),
                  if (childAge != null)
                    pw.Text('Age: $childAge years',
                        style: const pw.TextStyle(fontSize: 13, color: PdfColors.white)),
                  pw.SizedBox(width: 24),
                  pw.Text(
                    'Category: ${(result.category as String).toUpperCase()}',
                    style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                  ),
                  pw.SizedBox(width: 24),
                  pw.Text(
                    'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                    style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                  ),
                ]),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Score Summary ────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(children: [
                  pw.Text(
                    '${result.ranScore}/100',
                    style: pw.TextStyle(
                      fontSize: 36, fontWeight: pw.FontWeight.bold,
                      color: riskColor,
                    ),
                  ),
                  pw.Text('RAN Score',
                      style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ]),
                pw.Column(children: [
                  pw.Text(
                    '${result.accuracyCount}/5',
                    style: pw.TextStyle(
                      fontSize: 28, fontWeight: pw.FontWeight.bold,
                      color: (result.accuracyCount as int) == 5
                          ? PdfColors.green700 : PdfColors.orange700,
                    ),
                  ),
                  pw.Text('Accuracy',
                      style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ]),
                pw.Column(children: [
                  pw.Text(
                    result.namingTimeS != null
                        ? '${(result.namingTimeS as double).toStringAsFixed(1)}s'
                        : '—',
                    style: pw.TextStyle(
                      fontSize: 28, fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blueGrey700,
                    ),
                  ),
                  pw.Text('Naming Time',
                      style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ]),
                pw.Column(children: [
                  pw.Text(
                    result.riskLevel as String,
                    style: pw.TextStyle(
                      fontSize: 18, fontWeight: pw.FontWeight.bold,
                      color: riskColor,
                    ),
                  ),
                  pw.Text('Risk Level',
                      style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ]),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // ── Transcription ────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Transcription',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
                pw.SizedBox(height: 4),
                pw.Text(
                  '"${result.rawTranscription}"',
                  style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 20),

          // ── Per-Item Results ─────────────────────────────
          pw.Text('Per-Item Results',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            columnWidths: {
              0: const pw.FlexColumnWidth(0.5),
              1: const pw.FlexColumnWidth(1.5),
              2: const pw.FlexColumnWidth(1.5),
              3: const pw.FlexColumnWidth(1.5),
              4: const pw.FlexColumnWidth(1),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: ['#', 'Expected', 'Spoken', 'Error Type', 'Hesitation']
                    .map((h) => pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Text(h,
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 11)),
                ))
                    .toList(),
              ),
              ...(result.itemResults as List).map((item) {
                final isCorrect = item.correct as bool;
                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: isCorrect
                        ? PdfColor.fromHex('E6F9F0')
                        : PdfColor.fromHex('FDECEA'),
                  ),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('#${item.position}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text(item.expected as String,
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text(item.spoken as String,
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text(item.errorType as String,
                          style: pw.TextStyle(
                            fontSize: 11,
                            color: isCorrect ? PdfColors.green700 : PdfColors.orange700,
                          )),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text(
                        (item.hesitation as bool) ? 'Yes' : 'No',
                        style: pw.TextStyle(
                          fontSize: 11,
                          color: (item.hesitation as bool)
                              ? PdfColors.orange700 : PdfColors.grey700,
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 20),

          // ── Timing & Errors ──────────────────────────────
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Timing',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 13)),
                      pw.SizedBox(height: 8),
                      pw.Text(
                          'Mean pause: ${result.meanPauseMs != null ? "${result.meanPauseMs}ms" : "—"}',
                          style: const pw.TextStyle(fontSize: 11)),
                      pw.Text(
                          'Mean articulation: ${result.meanArticMs != null ? "${result.meanArticMs}ms" : "—"}',
                          style: const pw.TextStyle(fontSize: 11)),
                      pw.Text(
                          'Hesitations: ${result.hesitationCount}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Error Breakdown',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 13)),
                      pw.SizedBox(height: 8),
                      ...(result.errorTypes as Map<String, int>).entries.map(
                            (e) => pw.Text('${e.key}: ${e.value}',
                            style: const pw.TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 20),

          // ── Age Norm ─────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: normColor),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Age Norm (Age ${result.studentAge})',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
                pw.SizedBox(height: 6),
                if (result.normLowerS != null)
                  pw.Text(
                    'Expected range: ${result.normLowerS}s – ${result.normUpperS}s',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                if (result.namingTimeS != null)
                  pw.Text(
                    'Student time: ${(result.namingTimeS as double).toStringAsFixed(2)}s',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                if (result.zScore != null)
                  pw.Text('z-score: ${result.zScore}',
                      style: const pw.TextStyle(fontSize: 11)),
                pw.SizedBox(height: 4),
                pw.Text(
                  result.normStatus as String,
                  style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, fontSize: 12, color: normColor),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 20),

          // ── Score Breakdown ──────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Score Breakdown',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
                pw.SizedBox(height: 8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: [
                    _pdfScoreStat('Accuracy (max 40)', '${result.accuracyPts}'),
                    _pdfScoreStat('Speed vs norm (max 30)', '${result.speedPts}'),
                    _pdfScoreStat('Hesitations (max 15)', '${result.hesitPts}'),
                    _pdfScoreStat('Error pattern (max 15)', '${result.errorPts}'),
                  ],
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Total: ${result.ranScore}/100 — ${result.riskLevel}',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, fontSize: 14, color: riskColor,
                  ),
                ),
              ],
            ),
          ),

          pw.SizedBox(height: 24),
          pw.Divider(),
          pw.SizedBox(height: 6),
          pw.Text(
            'Generated by Dyssist — Quick Naming Assessment Module  |  This is a screening tool, not a clinical diagnosis.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    );

    return pdf.save();
  }

  pw.Widget _pdfScoreStat(String label, String value) {
    return pw.Column(children: [
      pw.Text(value,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)),
      pw.Text(label,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ]);
  }

  Future<void> downloadReport(Uint8List pdfBytes, String childName) async {
    final filename =
        'dyssist_report_${childName.toLowerCase().replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}.pdf';

    if (kIsWeb) {
      await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
    } else {
      await Printing.sharePdf(bytes: pdfBytes, filename: filename);
    }
  }

  // ── Phonics Quiz Report ───────────────────────────────────────────────────

  // Future<Uint8List> generatePhonicReport({
  //   required String childName,
  //   required int? childAge,
  //   required String modeName,
  //   required int totalQuestions,
  //   required int correctAnswers,
  //   required int accuracyPercent,
  //   required String grade,
  //   required String gradeLabel,
  //   required List<Map<String, dynamic>> breakdown,
  // }) async {
  //   final pdf = pw.Document();
  //
  //   PdfColor gradeColor;
  //   if (accuracyPercent >= 80) {
  //     gradeColor = PdfColors.green700;
  //   } else if (accuracyPercent >= 60) {
  //     gradeColor = PdfColors.blue700;
  //   } else if (accuracyPercent >= 40) {
  //     gradeColor = PdfColors.orange700;
  //   } else {
  //     gradeColor = PdfColors.red700;
  //   }
  //
  //   pdf.addPage(
  //     pw.MultiPage(
  //       pageFormat: PdfPageFormat.a4,
  //       margin: const pw.EdgeInsets.all(40),
  //       build: (context) => [
  //         pw.Container(
  //           padding: const pw.EdgeInsets.all(24),
  //           decoration: pw.BoxDecoration(
  //             color: const PdfColor.fromInt(0xFF7C3AED),
  //             borderRadius: pw.BorderRadius.circular(12),
  //           ),
  //           child: pw.Column(
  //             crossAxisAlignment: pw.CrossAxisAlignment.start,
  //             children: [
  //               pw.Text(
  //                 'Phonics Assessment Report \u2014 $modeName',
  //                 style: pw.TextStyle(
  //                   fontSize: 20,
  //                   fontWeight: pw.FontWeight.bold,
  //                   color: PdfColors.white,
  //                 ),
  //               ),
  //               pw.SizedBox(height: 4),
  //               pw.Text(
  //                 'Dyssist \u2014 AI-Powered Dyslexia Assessment Platform',
  //                 style: const pw.TextStyle(fontSize: 12, color: PdfColors.white),
  //               ),
  //               pw.SizedBox(height: 12),
  //               pw.Row(children: [
  //                 pw.Text('Child: $childName',
  //                     style: const pw.TextStyle(fontSize: 12, color: PdfColors.white)),
  //                 pw.SizedBox(width: 24),
  //                 if (childAge != null)
  //                   pw.Text('Age: $childAge years',
  //                       style: const pw.TextStyle(fontSize: 12, color: PdfColors.white)),
  //                 pw.SizedBox(width: 24),
  //                 pw.Text(
  //                   'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
  //                   style: const pw.TextStyle(fontSize: 12, color: PdfColors.white),
  //                 ),
  //               ]),
  //             ],
  //           ),
  //         ),
  //         pw.SizedBox(height: 24),
  //         pw.Container(
  //           padding: const pw.EdgeInsets.all(20),
  //           decoration: pw.BoxDecoration(
  //             border: pw.Border.all(color: PdfColors.grey300),
  //             borderRadius: pw.BorderRadius.circular(10),
  //           ),
  //           child: pw.Row(
  //             mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
  //             children: [
  //               pw.Column(children: [
  //                 pw.Text('$accuracyPercent%',
  //                     style: pw.TextStyle(
  //                         fontSize: 36, fontWeight: pw.FontWeight.bold, color: gradeColor)),
  //                 pw.Text('Accuracy',
  //                     style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
  //               ]),
  //               pw.Column(children: [
  //                 pw.Text('Grade $grade',
  //                     style: pw.TextStyle(
  //                         fontSize: 24, fontWeight: pw.FontWeight.bold, color: gradeColor)),
  //                 pw.Text(gradeLabel,
  //                     style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
  //               ]),
  //               pw.Column(children: [
  //                 pw.Text('$correctAnswers/$totalQuestions',
  //                     style: pw.TextStyle(
  //                         fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
  //                 pw.Text('Correct Answers',
  //                     style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
  //               ]),
  //             ],
  //           ),
  //         ),
  //         pw.SizedBox(height: 24),
  //         pw.Text('Question-by-Question Review',
  //             style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
  //         pw.SizedBox(height: 12),
  //         ...breakdown.asMap().entries.map((entry) {
  //           final i = entry.key;
  //           final r = entry.value;
  //           final isCorrect = r['isCorrect'] as bool? ?? false;
  //           final prompt   = r['prompt']?.toString() ?? '';
  //           final spoken   = r['spoken']?.toString() ?? '(no answer)';
  //           final expected = r['correct']?.toString() ?? '';
  //           final ms       = (r['responseTimeMs'] as num?)?.toInt() ?? 0;
  //           return pw.Container(
  //             margin: const pw.EdgeInsets.only(bottom: 8),
  //             padding: const pw.EdgeInsets.all(10),
  //             decoration: pw.BoxDecoration(
  //               color: isCorrect ? PdfColor.fromHex('E6F9F0') : PdfColor.fromHex('FDECEA'),
  //               borderRadius: pw.BorderRadius.circular(8),
  //             ),
  //             child: pw.Row(
  //               crossAxisAlignment: pw.CrossAxisAlignment.start,
  //               children: [
  //                 pw.Text(isCorrect ? '\u2713' : '\u2717',
  //                     style: pw.TextStyle(
  //                         fontSize: 14, fontWeight: pw.FontWeight.bold,
  //                         color: isCorrect ? PdfColors.green700 : PdfColors.red700)),
  //                 pw.SizedBox(width: 10),
  //                 pw.Expanded(
  //                   child: pw.Column(
  //                     crossAxisAlignment: pw.CrossAxisAlignment.start,
  //                     children: [
  //                       pw.Text('Q${i + 1}: "$prompt"',
  //                           style: pw.TextStyle(
  //                               fontSize: 11, fontWeight: pw.FontWeight.bold)),
  //                       pw.SizedBox(height: 3),
  //                       pw.Text(
  //                         'Heard: $spoken  |  Expected: $expected  |  Time: ${(ms / 1000).toStringAsFixed(1)}s',
  //                         style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           );
  //         }),
  //         pw.SizedBox(height: 24),
  //         pw.Divider(),
  //         pw.SizedBox(height: 8),
  //         pw.Text(
  //           'Generated by Dyssist \u2014 AI-Powered Dyslexia Assessment Platform',
  //           style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey500),
  //           textAlign: pw.TextAlign.center,
  //         ),
  //       ],
  //     ),
  //   );
  //   return pdf.save();
  // }


  /// Specialized report for Letter & Word Fun modules
  Future<Uint8List> generateFunReport({
    required String childName,
    int? childAge,
    required String modeName,
    required String itemLabel,
    required double scorePercent,
    required List<Map<String, dynamic>> history,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // ── Header ──────────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFF7C3AED), // Purple for Fun modules
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '$modeName Assessment',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Dyssist — Letter & Word Recognition Report',
                  style: const pw.TextStyle(
                    fontSize: 13,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  children: [
                    pw.Text(
                      'Child: $childName',
                      style: const pw.TextStyle(
                          fontSize: 13, color: PdfColors.white),
                    ),
                    pw.SizedBox(width: 24),
                    if (childAge != null)
                      pw.Text(
                        'Age: $childAge years',
                        style: const pw.TextStyle(
                            fontSize: 13, color: PdfColors.white),
                      ),
                    pw.SizedBox(width: 24),
                    pw.Text(
                      'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                      style: const pw.TextStyle(
                          fontSize: 13, color: PdfColors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Summary Card ────────────────────────────────
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      '${scorePercent.toStringAsFixed(1)}%',
                      style: pw.TextStyle(
                        fontSize: 36,
                        fontWeight: pw.FontWeight.bold,
                        color: scorePercent >= 70 ? PdfColors.green700 : PdfColors.orange700,
                      ),
                    ),
                    pw.Text('Overall Accuracy',
                        style: const pw.TextStyle(
                            fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      '${history.where((h) => h['correct'] == true).length}/${history.length}',
                      style: pw.TextStyle(
                        fontSize: 28,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey800,
                      ),
                    ),
                    pw.Text('Correct Attempts',
                        style: const pw.TextStyle(
                            fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // ── Detailed History ─────────────────────────────
          pw.Text(
            '$itemLabel Breakdown', // Changed from 'Word/Letter Breakdown'
            style: pw.TextStyle(
                fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          ...history.asMap().entries.map((entry) {
            final i = entry.key;
            final h = entry.value;
            final isCorrect = h['correct'] == true;

            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: isCorrect
                    ? PdfColor.fromHex('E6F9F0')
                    : PdfColor.fromHex('FDECEA'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                children: [
                  pw.Text(
                    isCorrect ? '✓' : '✗',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: isCorrect ? PdfColors.green700 : PdfColors.red700,
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Text(
                    '$itemLabel: ${h['prompt']}', // Changed from 'Word/Letter:'
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: pw.Text(
                      'You said: "${h['spoken']}"',
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                    ),
                  ),
                  pw.Text(
                    isCorrect ? 'MATCH' : 'MISMATCH',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: isCorrect ? PdfColors.green : PdfColors.red,
                    ),
                  ),
                ],
              ),
            );
          }),

          pw.SizedBox(height: 24),
          pw.Divider(),
          pw.Text(
            'Generated by Dyssist — Letter & Word Assessment Module',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    );

    return pdf.save();
  }


  /// Specialized report for the RAN (Rapid Automatized Naming) module
  Future<Uint8List> generateRanReport({
    required String childName,
    required int? childAge,
    required dynamic result, // RanResult
  }) async {
    final pdf = pw.Document();

    // Determine colors
    PdfColor riskColor;
    PdfColor riskBgColor;
    if (result.riskLevel.toLowerCase().contains('high')) {
      riskColor = PdfColors.red700;
      riskBgColor = PdfColor.fromHex('FDECEA');
    } else if (result.riskLevel.toLowerCase().contains('moderate') || result.riskLevel.toLowerCase().contains('mild')) {
      riskColor = PdfColors.orange700;
      riskBgColor = PdfColor.fromHex('FFF8E1');
    } else {
      riskColor = PdfColors.green700;
      riskBgColor = PdfColor.fromHex('E6F9F0');
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // Header
          pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFF10B981), // Emerald/Green for RAN
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Rapid Automatized Naming (RAN) Report',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Dyssist — Processing Speed & Literacy Screening',
                  style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  children: [
                    pw.Text('Child: $childName', style: const pw.TextStyle(fontSize: 13, color: PdfColors.white)),
                    pw.SizedBox(width: 24),
                    if (childAge != null)
                      pw.Text('Age: $childAge years', style: const pw.TextStyle(fontSize: 13, color: PdfColors.white)),
                    pw.SizedBox(width: 24),
                    pw.Text(
                      'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                      style: const pw.TextStyle(fontSize: 13, color: PdfColors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // Summary Stats
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      '${result.ranScore}',
                      style: pw.TextStyle(fontSize: 36, fontWeight: pw.FontWeight.bold, color: riskColor),
                    ),
                    pw.Text('RAN Score', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      result.riskLevel,
                      style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: riskColor),
                    ),
                    pw.Text('Risk Level', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      '${result.accuracyCount}/5',
                      style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800),
                    ),
                    pw.Text('Accuracy', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // Detailed Timing
          pw.Text('Timing & Process Metrics', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _ranStatCard('Total Time', '${result.namingTimeS?.toStringAsFixed(1)}s'),
              _ranStatCard('Mean Pause', '${result.meanPauseMs}ms'),
              _ranStatCard('Mean Articulation', '${result.meanArticMs}ms'),
            ],
          ),
          pw.SizedBox(height: 24),

          // Item Results
          pw.Text('Per-Item Analysis', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey200),
            columnWidths: {
              0: const pw.FixedColumnWidth(30),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(2),
              3: const pw.FlexColumnWidth(2),
              4: const pw.FixedColumnWidth(60),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: ['#', 'Expected', 'Spoken', 'Error Type', 'Correct'].map((h) => pw.Padding(
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Text(h, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                )).toList(),
              ),
              ...result.itemResults.map((item) => pw.TableRow(
                children: [
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text('${item.position}', style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item.expected.toUpperCase(), style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item.spoken.toUpperCase(), style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item.errorType, style: const pw.TextStyle(fontSize: 9))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(item.correct ? 'YES' : 'NO', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: item.correct ? PdfColors.green : PdfColors.red))),
                ],
              )),
            ],
          ),
          pw.SizedBox(height: 24),

          pw.Divider(),
          pw.Text(
            'Generated by Dyssist — Rapid Automatized Naming Module',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    );

    return pdf.save();
  }

  pw.Widget _ranStatCard(String label, String value) {
    return pw.Container(
      width: 120,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey50,
        border: pw.Border.all(color: PdfColors.grey200),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
          pw.SizedBox(height: 4),
          pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }
}

final reportService = ReportService();
