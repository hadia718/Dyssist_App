import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/report_service.dart';
import '../../services/assessment_models.dart';
import '../../providers/companion_controller.dart';

class AssessmentCompleteScreen extends StatefulWidget {
  final ScoreResult? score;
  final List<AssessmentResult>? results;
  final List<AssessmentQuestion>? questions;
  final String childName;
  final int? childAge;
  final VoidCallback onReturnHome;

  const AssessmentCompleteScreen({
    super.key,
    this.score,
    this.results,
    this.questions,
    required this.childName,
    this.childAge,
    required this.onReturnHome,
  });

  @override
  State<AssessmentCompleteScreen> createState() =>
      _AssessmentCompleteScreenState();
}

class _AssessmentCompleteScreenState
    extends State<AssessmentCompleteScreen> {
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CompanionController>().updateScreenContext({
          'screen': 'assessment_complete',
          'risk_level': widget.score?.riskLevel,
          'description': 'Child just finished an assessment and is viewing '
              'their results/score screen.',
        });
      }
    });
  }

  Color get _riskColor {
    switch (widget.score?.riskLevel) {
      case 'low_risk':
        return const Color(0xFF10B981);
      case 'at_risk':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFFEF4444);
    }
  }

  Color get _riskBg {
    switch (widget.score?.riskLevel) {
      case 'low_risk':
        return const Color(0xFFE6F9F0);
      case 'at_risk':
        return const Color(0xFFFFF8E1);
      default:
        return const Color(0xFFFDECEA);
    }
  }

  Future<void> _handleDownload() async {
    if (widget.score == null ||
        widget.results == null ||
        widget.questions == null) return;

    setState(() => _isGenerating = true);
    try {
      final bytes = await reportService.generateReport(
        childName: widget.childName,
        childAge: widget.childAge,
        score: widget.score!,
        results: widget.results!,
        questions: widget.questions!,
      );
      final saved = await reportService.downloadReport(bytes, widget.childName);
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not generate report: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        widget.onReturnHome();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final score = widget.score;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),

              // Trophy
              const Center(
                child: Text('🏆', style: TextStyle(fontSize: 80)),
              ),
              const SizedBox(height: 16),

              const Text(
                'Assessment Complete!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Great job, ${widget.childName}!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 32),

              if (score != null) ...[
                // Score card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 16,
                          offset: Offset(0, 4)),
                    ],
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${score.totalScore}%',
                        style: TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w900,
                          color: _riskColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: _riskBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${score.riskEmoji} ${score.riskLabel}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _riskColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        score.interpretation,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                            height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Category breakdown
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 16,
                          offset: Offset(0, 4)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Category Breakdown',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333)),
                      ),
                      const SizedBox(height: 16),
                      ...score.scoreBreakdown.entries.map((e) {
                        final data =
                        e.value as Map<String, dynamic>;
                        final pct =
                        (data['pct'] as num).toDouble();
                        return Padding(
                          padding:
                          const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      _catLabel(e.key),
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF6B7280)),
                                    ),
                                  ),
                                  Text(
                                    '${data['correct']}/${data['total']}',
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF333333)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius:
                                BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: pct / 100,
                                  minHeight: 8,
                                  backgroundColor:
                                  const Color(0xFFE5E7EB),
                                  valueColor:
                                  AlwaysStoppedAnimation<Color>(
                                    pct >= 70
                                        ? const Color(0xFF10B981)
                                        : pct >= 40
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFFEF4444),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Download button
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x666366F1),
                          blurRadius: 16,
                          offset: Offset(0, 4)),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed:
                    _isGenerating ? null : _handleDownload,
                    icon: _isGenerating
                        ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.download_rounded,
                        color: Colors.white),
                    label: Text(
                      _isGenerating
                          ? 'Generating...'
                          : 'Download Report (PDF)',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Return home button
              OutlinedButton(
                onPressed: widget.onReturnHome,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: const BorderSide(
                      color: Color(0xFF6366F1), width: 2),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text(
                  'Return Home',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6366F1)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  String _catLabel(String cat) {
    const labels = {
      'rhyme_detection': '🎵 Rhyme Detection',
      'initial_sound': '🔤 Initial Sound',
      'blending': '🔗 Blending',
      'segmentation': '✂️ Segmentation',
      'deletion': '🗑️ Deletion',
    };
    return labels[cat] ?? cat;
  }
}