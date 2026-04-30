import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'assessment_models.dart'; // ← replace assessment_service import
import 'package:flutter/foundation.dart';
import '../../services/writing_api_service.dart';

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
            final matchingQuestions = questions.where((q) => q.id == r.questionId).toList();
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

  /// Download PDF on web / share on mobile
  Future<void> downloadReport(Uint8List pdfBytes, String childName) async {
    final filename =
        'dyssist_report_${childName.toLowerCase().replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}.pdf';

    if (kIsWeb) {
      await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
    } else {
      await Printing.sharePdf(bytes: pdfBytes, filename: filename);
    }
  }

  /// Specialized report for Letter & Word Fun modules
  Future<Uint8List> generateFunReport({
    required String childName,
    required String modeName,
    required String itemLabel, // New parameter
    required double scorePercent,
    required List<Map<String, dynamic>> history, // [{prompt, answer, spoken, correct}]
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
}

final reportService = ReportService();