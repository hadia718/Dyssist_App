import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'activity_report_service.dart';
import 'dashboard_data_service.dart';
import 'supabase_client.dart';
import 'report_saver.dart';

class ParentProgressReportService {
  ParentProgressReportService._();

  static Future<Uint8List> generate({
    required Map<String, dynamic> child,
  }) async {
    final childId = child['id']?.toString() ?? '';
    final childName = child['name']?.toString() ?? 'Child';
    final results = await Future.wait<dynamic>([
      ActivityReportService.fetch(childId),
      dashboardDataService.getChildAssessmentSummary(childId),
      supabase
          .from('child_skill_state')
          .select('skill_tag, mastery_score, priority_score, attempts_counted, band')
          .eq('child_id', childId)
          .order('priority_score', ascending: false),
      supabase
          .from('child_achievements')
          .select('achievement_code, earned_at, claimed_at')
          .eq('child_id', childId)
          .order('earned_at', ascending: false),
    ]);

    final activity = results[0] as ActivityReportSummary;
    final assessments = Map<String, dynamic>.from(results[1]);
    final skills = List<Map<String, dynamic>>.from(results[2]);
    final achievements = List<Map<String, dynamic>>.from(results[3]);

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text('Dyssist Progress Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text('$childName • Age ${child['age'] ?? '—'} • Grade ${child['grade'] ?? '—'}'),
          pw.SizedBox(height: 18),
          _section('Learning activity summary', [
            'Total activities: ${activity.total}',
            'Completed: ${activity.complete}',
            'In progress: ${activity.inProgress}',
            'Not started: ${activity.incomplete}',
            'Star-shards earned from sessions: ${activity.totalPoints}',
          ]),
          pw.SizedBox(height: 14),
          pw.Text('Recent activities', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (activity.items.where((e) => e.lastStartedAt != null).isEmpty)
            pw.Text('No learning activity history yet.')
          else
            pw.Table.fromTextArray(
              headers: const ['Activity', 'Status', 'Sessions', 'Points'],
              data: activity.items.where((e) => e.lastStartedAt != null).take(12).map((e) => [e.name, e.status, '${e.sessions}', '${e.points}']).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
          pw.SizedBox(height: 14),
          pw.Text('Skill state', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (skills.isEmpty)
            pw.Text('Not enough practice evidence yet.')
          else
            pw.Table.fromTextArray(
              headers: const ['Skill', 'Mastery', 'Priority', 'Attempts', 'Band'],
              data: skills.take(12).map((s) => [
                (s['skill_tag'] ?? '').toString().replaceAll('_', ' '),
                s['mastery_score']?.toString() ?? '—',
                (s['priority_score'] as num?)?.toStringAsFixed(1) ?? '—',
                s['attempts_counted']?.toString() ?? '0',
                s['band']?.toString() ?? '—',
              ]).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
          pw.SizedBox(height: 14),
          pw.Text('Latest assessments', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          ..._assessmentLines(assessments).map((e) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: pw.Text(e))),
          pw.SizedBox(height: 14),
          pw.Text('Achievements', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (achievements.isEmpty)
            pw.Text('No achievements earned yet.')
          else
            ...achievements.take(10).map((a) => pw.Text('• ${(a['achievement_code'] ?? '').toString().replaceAll('_', ' ')}')),
          pw.SizedBox(height: 18),
          pw.Text('Generated from saved Dyssist learning records. Metrics are shown only when supporting data exists.', style: const pw.TextStyle(fontSize: 8)),
        ],
      ),
    );
    return pdf.save();
  }

  static pw.Widget _section(String title, List<String> lines) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          ...lines.map((e) => pw.Text('• $e')),
        ],
      );

  static List<String> _assessmentLines(Map<String, dynamic> s) {
    final out = <String>[];
    final sound = s['sound_game'];
    if (sound is Map) out.add('Sound Games: ${sound['total_score'] ?? '—'}%${sound['risk_level'] != null ? ' • ${sound['risk_level']}' : ''}');
    final phonics = s['phonics'];
    if (phonics is Map) out.add('Reading Fun: ${phonics['accuracy_percent'] ?? '—'}%');
    final ran = s['ran'];
    if (ran is Map) out.add('Quick Naming: ${ran['ran_score'] ?? '—'}${ran['risk_level'] != null ? ' • ${ran['risk_level']}' : ''}');
    final writing = s['writing'];
    if (writing is Map) out.add('Writing Quest: ${writing['risk_level'] ?? writing['prediction'] ?? 'result available'}');
    if (out.isEmpty) out.add('No completed assessment results yet.');
    return out;
  }

  /// Saves the report as a file (see ReportSaver); returns a message to
  /// show, or null if the user cancelled.
  static Future<String?> export({required Map<String, dynamic> child}) async {
    final bytes = await generate(child: child);
    final name = (child['name'] ?? 'child').toString().toLowerCase().replaceAll(' ', '_');
    return ReportSaver.save(bytes, 'dyssist_${name}_progress_report.pdf');
  }

  static Future<void> share({required Map<String, dynamic> child}) async {
    final bytes = await generate(child: child);
    final name = (child['name'] ?? 'child').toString().toLowerCase().replaceAll(' ', '_');
    await Printing.sharePdf(bytes: bytes, filename: 'dyssist_${name}_progress_report.pdf');
  }
}
