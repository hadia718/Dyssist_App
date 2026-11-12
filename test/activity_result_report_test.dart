import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dyssist/services/activity_report.dart';
import 'package:dyssist/services/activity_run_log.dart';
import 'package:dyssist/services/session_report_loader.dart';
import 'package:dyssist/widgets/activity_result_report.dart';
import 'package:dyssist/widgets/report_download_button.dart';
import 'package:dyssist/screens/shared/activity_report_screen.dart';

void fillRun(String id, {Duration took = const Duration(minutes: 4, seconds: 12)}) {
  ActivityRunLog.startAt(id, DateTime.now().subtract(took));
  final words = ['cat', 'dog', 'ship', 'chip', 'frog', 'tree', 'blue', 'sun', 'moon', 'star'];
  for (var i = 0; i < words.length; i++) {
    ActivityRunLog.attempt(id,
        skillTag: i.isEven ? 'cvc_short_a' : 'blend_bl',
        target: words[i],
        answer: i % 3 == 0 ? 'wrong' : words[i],
        correct: i % 3 != 0,
        responseTimeMs: 1500 + i * 300,
        usedHint: i == 4);
  }
}

void main() {
  for (final size in const [Size(320, 640), Size(412, 915), Size(768, 1024)]) {
    testWidgets('child view: score box, skills and PDF only, at $size and 1.15x text',
        (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final id = 'practice-${size.width}';
      fillRun(id);

      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.15)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: ActivityResultReport(sessionId: id, activityName: 'Sound Smash', levelNumber: 3),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('60%'), findsOneWidget); // 6 of 10 correct
      expect(find.textContaining('Finished '), findsOneWidget);
      expect(find.textContaining('took 4 min 12 sec'), findsOneWidget);
      expect(find.text('🧠 Skill breakdown'), findsOneWidget);
      expect(find.text('Download Report (PDF)'), findsOneWidget);
      // The rest lives in the PDF only.
      expect(find.text('🕒 Session details'), findsNothing);
      expect(find.text('📝 Question by question'), findsNothing);
      expect(find.text('💡 What this means'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unscored activity shows only when and how long, plus PDF', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ActivityResultReport(
            activityName: 'Reading Time',
            startedAt: DateTime.now().subtract(const Duration(minutes: 3, seconds: 20)),
            scored: false,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('took 3 min 20 sec'), findsOneWidget);
    expect(find.text('🧠 Skill breakdown'), findsNothing);
    expect(find.text('Download Report (PDF)'), findsOneWidget);
  });

  testWidgets('the child PDF holds the full report', (tester) async {
    fillRun('practice-pdf');
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ActivityResultReport(sessionId: 'practice-pdf', activityName: 'Word Vines', levelNumber: 2),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(ActivityResultReport)) as dynamic;
    final ActivityReportData data = state.data as ActivityReportData;
    expect(data.attempts, hasLength(10));
    expect(data.guidance, isNotEmpty);
    final Uint8List bytes = (await tester.runAsync(data.buildPdf))!;
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(1000));
  });

  test('a report stored in a notification comes back complete', () async {
    final original = ActivityReportData(
      activityName: 'Monster Names',
      childName: 'Ayesha',
      levelNumber: 2,
      accuracyOverride: 63,
      startedAt: DateTime(2026, 11, 10, 15, 24, 24),
      completedAt: DateTime(2026, 11, 10, 15, 30),
      attempts: const [
        ReportAttempt(skill: 'Three-sound words', target: 'zib', answer: 'zib', correct: true, responseMs: 3200, usedHint: false),
        ReportAttempt(skill: 'Letter blends', target: 'plin', answer: 'pin', correct: false, responseMs: 6100, usedHint: true),
      ],
    ).withAssignment(ReportAssignment(
      title: 'Monster Names, Level 2',
      teacherName: 'Ms Khan',
      assignedAt: DateTime(2026, 11, 8, 9),
      dueDate: DateTime(2026, 11, 12),
    ));

    // Through JSON, as it is stored in notifications.metadata.
    final restored = ActivityReportData.tryFromJson(
        jsonDecode(jsonEncode(original.toJson())))!;

    expect(restored.activityName, 'Monster Names');
    expect(restored.childName, 'Ayesha');
    expect(restored.percent, 63);
    expect(restored.timeTaken, const Duration(minutes: 5, seconds: 36));
    expect(restored.completedAt, original.completedAt);
    expect(restored.attempts.map((a) => a.target), ['zib', 'plin']);
    expect(restored.attempts.last.usedHint, isTrue);
    expect(restored.assignment!.teacherName, 'Ms Khan');
    expect(restored.assignment!.title, 'Monster Names, Level 2');

    final bytes = await restored.buildPdf();
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('a broken stored report is ignored, not a crash', () {
    expect(ActivityReportData.tryFromJson(null), isNull);
    expect(ActivityReportData.tryFromJson('nonsense'), isNull);
  });

  test('a database session becomes a full report (history download)', () async {
    final report = SessionReportLoader.fromRows(
      {
        'id': 's1',
        'child_id': 'c1',
        'level_number': 2,
        'started_at': '2026-11-10T10:24:24Z',
        'completed_at': '2026-11-10T10:30:00Z',
        'accuracy_percent': 63,
        'correct_count': 5,
        'total_rounds': 8,
        'activities': {'code': 'monster_names', 'name': 'Monster Names'},
      },
      [
        {'skill_tag': 'decoding_cvc', 'target_text': 'zib', 'selected_answer': 'zib', 'was_correct': true, 'response_time_ms': 3200, 'used_hint': false},
        {'skill_tag': 'decoding_blend', 'target_text': 'plin', 'selected_answer': 'pin', 'was_correct': false, 'response_time_ms': 6100, 'used_hint': true},
      ],
      'Ayesha',
    );
    expect(report.activityName, 'Monster Names');
    expect(report.percent, 63);
    expect(report.levelNumber, 2);
    expect(report.timeTaken, const Duration(minutes: 5, seconds: 36));
    expect(report.attempts, hasLength(2));
    expect(report.scored, isTrue);
    final bytes = await report.buildPdf();
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');

    final reading = SessionReportLoader.fromRows(
        {'started_at': null, 'completed_at': '2026-11-10T10:30:00Z', 'activities': {'code': 'reading_time'}},
        const [], null);
    expect(reading.scored, isFalse);
    expect(reading.childName, 'Your child');
  });

  test('assessment history rows give a report with their risk level', () async {
    final quickNaming = (await SessionReportLoader.loadAssessment({
      'kind': 'assessment',
      'source': 'ran_results',
      'task_category': 'Quick Naming',
      'total_score': 74,
      'risk_level': 'Moderate Risk',
      'session_duration_ms': 95000,
      'completed_at': '2026-11-10T10:30:00Z',
    }, childName: 'Ayesha'))!;
    expect(quickNaming.activityName, 'Quick Naming');
    expect(quickNaming.percent, 74);
    expect(quickNaming.riskLevel, 'Moderate Risk');
    expect(quickNaming.timeTaken, const Duration(seconds: 95));

    final writing = (await SessionReportLoader.loadAssessment({
      'kind': 'assessment',
      'source': 'writing_assessments',
      'task_category': 'Writing Quest',
      'total_score': null,
      'risk_level': 'Low Risk',
      'completed_at': '2026-11-10T10:30:00Z',
    }))!;
    expect(writing.scored, isFalse); // a risk result, not a score
    expect(writing.riskLevel, 'Low Risk');
    final restored = ActivityReportData.tryFromJson(writing.toJson())!;
    expect(restored.riskLevel, 'Low Risk');
    expect(String.fromCharCodes((await writing.buildPdf()).take(4)), '%PDF');
  });

  ActivityReportData sampleReport() => ActivityReportData(
        activityName: 'Monster Names',
        childName: 'Ayesha',
        levelNumber: 2,
        accuracyOverride: 63,
        startedAt: DateTime(2026, 11, 10, 15, 24, 24),
        completedAt: DateTime(2026, 11, 10, 15, 30),
        attempts: const [
          ReportAttempt(skill: 'Three-sound words like "cat"', target: 'zib', answer: 'zib', correct: true, responseMs: 3200, usedHint: false),
          ReportAttempt(skill: 'Letter blends like "bl" and "st"', target: 'plin', answer: 'pin', correct: false, responseMs: 6100, usedHint: true),
        ],
      ).withAssignment(ReportAssignment(
        title: 'Monster Names, Level 2',
        teacherName: 'Ms Khan',
        assignedAt: DateTime(2026, 11, 8, 9),
        dueDate: DateTime(2026, 11, 12),
      ));

  testWidgets('detailed report screen shows every section, no overflow on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 2, 4000 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 4000), textScaler: TextScaler.linear(1.15)),
        child: ActivityReportScreen(report: sampleReport()),
      ),
    ));
    await tester.pumpAndSettle();
    for (final title in [
      '📊 Monster Names Report', '📋 Assignment', '🕒 Session details',
      '🧠 Skill breakdown', '📝 Question by question', '💡 What this means',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('Ms Khan'), findsOneWidget);
    expect(find.text('5 min 36 sec'), findsOneWidget);
    expect(find.text('Answered: pin'), findsOneWidget);
    expect(find.text('Download report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"View report" opens the detailed report; the PDF button sits beside it',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: ReportActions.load(loader: () async => sampleReport()))),
    ));
    expect(find.byTooltip('View report'), findsOneWidget);
    expect(find.byTooltip('Download report'), findsOneWidget);
    // View is on the left of the PDF icon.
    expect(tester.getCenter(find.byTooltip('View report')).dx,
        lessThan(tester.getCenter(find.byTooltip('Download report')).dx));
    await tester.tap(find.byTooltip('View report'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityReportScreen), findsOneWidget);
    expect(find.text('📝 Question by question'), findsOneWidget);
  });
}
