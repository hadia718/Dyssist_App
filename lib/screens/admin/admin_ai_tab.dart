import 'package:flutter/material.dart';
import 'dart:ui' as ui;

import '../../theme/themed_colors.dart';
class AdminAIModelsTab extends StatefulWidget {
  const AdminAIModelsTab({super.key});

  @override
  State<AdminAIModelsTab> createState() => _AdminAIModelsTabState();
}

class _AdminAIModelsTabState extends State<AdminAIModelsTab> {
  bool _isRunningTest = false;
  bool _isRetraining = false;

  final List<Map<String, dynamic>> _speechData = [
    {'day': 'Mon', 'accuracy': 94.2, 'failures': 5.8},
    {'day': 'Tue', 'accuracy': 95.1, 'failures': 4.9},
    {'day': 'Wed', 'accuracy': 93.8, 'failures': 6.2},
    {'day': 'Thu', 'accuracy': 94.7, 'failures': 5.3},
    {'day': 'Fri', 'accuracy': 96.2, 'failures': 3.8},
    {'day': 'Sat', 'accuracy': 95.5, 'failures': 4.5},
    {'day': 'Sun', 'accuracy': 96.8, 'failures': 3.2},
  ];

  final List<Map<String, dynamic>> _dyslexiaProfiles = [
    {'profile': 'Phonological', 'engagement': 92},
    {'profile': 'Surface', 'engagement': 88},
    {'profile': 'Visual', 'engagement': 76},
    {'profile': 'Mixed', 'engagement': 84},
    {'profile': 'Rapid Naming', 'engagement': 68},
    {'profile': 'Double Deficit', 'engagement': 81},
  ];

  // A getter so the colours follow the current theme.
  List<Map<String, dynamic>> get _accuracySegments => [
    {'label': 'Speech Recognition', 'percentage': 96.8, 'color': ThemedColors.bg(const Color(0xFF10B981))},
    {'label': 'Recommender', 'percentage': 84.2, 'color': ThemedColors.bg(const Color(0xFFF59E0B))},
    {'label': 'Classifier', 'percentage': 92.5, 'color': ThemedColors.bg(const Color(0xFF6366F1))},
    {'label': 'TTS', 'percentage': 98.1, 'color': ThemedColors.bg(const Color(0xFF8B5CF6))},
  ];

  final List<Map<String, dynamic>> _biasData = [
    {'demographic': 'Age 6-8', 'score': 94},
    {'demographic': 'Age 9-11', 'score': 96},
    {'demographic': 'Age 12-14', 'score': 93},
    {'demographic': 'US Accent', 'score': 97},
    {'demographic': 'UK Accent', 'score': 95},
    {'demographic': 'Non-Native', 'score': 88},
  ];

  final List<Map<String, dynamic>> _aiAlerts = [
    {
      'id': 1,
      'timestamp': '2 min ago',
      'severity': 'critical',
      'model': 'Speech Recognition Model B',
      'message': "Accuracy dropped 5% in 'b/d reversal' tasks",
      'metric': 'Accuracy',
      'change': '-5.2%',
    },
    {
      'id': 2,
      'timestamp': '15 min ago',
      'severity': 'warning',
      'model': 'Recommender Engine',
      'message': 'Low engagement detected for Rapid Naming profile',
      'metric': 'Engagement',
      'change': '-12%',
    },
    {
      'id': 3,
      'timestamp': '1 hour ago',
      'severity': 'info',
      'model': 'Text-to-Speech API',
      'message': 'Response time optimization complete',
      'metric': 'Latency',
      'change': '-23ms',
    },
    {
      'id': 4,
      'timestamp': '3 hours ago',
      'severity': 'warning',
      'model': 'Dyslexia Classifier',
      'message': 'Increased false positive rate for Visual subtype',
      'metric': 'Precision',
      'change': '+3.1%',
    },
    {
      'id': 5,
      'timestamp': '5 hours ago',
      'severity': 'info',
      'model': 'Speech Recognition Model A',
      'message': 'Noise filtering improvement deployed',
      'metric': 'Accuracy',
      'change': '+2.4%',
    },
  ];

  void _handleRunTest() {
    setState(() => _isRunningTest = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isRunningTest = false);
    });
  }

  void _handleRetrain() {
    setState(() => _isRetraining = true);
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) setState(() => _isRetraining = false);
    });
  }

  Color _engagementColor(int e) {
    if (e >= 85) return ThemedColors.bg(const Color(0xFF10B981));
    if (e >= 70) return ThemedColors.bg(const Color(0xFFF59E0B));
    return ThemedColors.bg(const Color(0xFFEF4444));
  }

  String _engagementLabel(int e) {
    if (e >= 85) return '✓ High';
    if (e >= 70) return '⚠ Medium';
    return '✗ Low';
  }

  Map<String, dynamic> _severityConfig(String severity) {
    switch (severity) {
      case 'critical':
        return {
          'bg': ThemedColors.bg(const Color(0xFFFEE2E2)),
          'border': ThemedColors.bg(const Color(0xFFFCA5A5)),
          'color': ThemedColors.bg(const Color(0xFFDC2626)),
          'icon': Icons.cancel,
        };
      case 'warning':
        return {
          'bg': ThemedColors.bg(const Color(0xFFFEF3C7)),
          'border': ThemedColors.bg(const Color(0xFFFCD34D)),
          'color': ThemedColors.bg(const Color(0xFFD97706)),
          'icon': Icons.error,
        };
      default:
        return {
          'bg': ThemedColors.bg(const Color(0xFFDBEAFE)),
          'border': ThemedColors.bg(const Color(0xFF93C5FD)),
          'color': ThemedColors.bg(const Color(0xFF2563EB)),
          'icon': Icons.check_circle,
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW > 700;
    final double totalPercentage = _accuracySegments.fold(
        0.0, (sum, s) => sum + (s['percentage'] as num).toDouble());
    final int minBiasScore = _biasData
        .map((d) => (d['score'] as num).toInt())
        .reduce((a, b) => a < b ? a : b);
    final bool hasLowEngagement =
    _dyslexiaProfiles.any((p) => (p['engagement'] as num).toInt() < 70);

    return Container(
      color: ThemedColors.bg(const Color(0xFFF1F3F9)),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(isWide ? 24 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────
            Row(
              children: [
                Icon(Icons.psychology,
                    color: ThemedColors.fg(const Color(0xFF6366F1)), size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'AI Model Oversight Panel',
                    style: TextStyle(
                      fontSize: isWide ? 22 : 18,
                      fontWeight: FontWeight.w900,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Real-time monitoring of core AI systems',
              style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
            ),
            const SizedBox(height: 20),

            // ── Overall Accuracy ─────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '🎯 Overall System Accuracy',
                              style: TextStyle(
                                fontSize: isWide ? 15 : 13,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(const Color(0xFF333333)),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Aggregated across all AI models',
                              style: TextStyle(
                                fontSize: isWide ? 13 : 11,
                                color: ThemedColors.fg(const Color(0xFF6B7280)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '94.3%',
                            style: TextStyle(
                              fontSize: isWide ? 32 : 26,
                              fontWeight: FontWeight.w900,
                              color: ThemedColors.fg(const Color(0xFF10B981)),
                              height: 1,
                            ),
                          ),
                          Text('Class Average',
                              style: TextStyle(
                                  fontSize: 11, color: ThemedColors.fg(Colors.grey[500]!))),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, constraints) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        height: 36,
                        width: constraints.maxWidth,
                        child: Row(
                          children: _accuracySegments.map((seg) {
                            final flex =
                                (seg['percentage'] as double) /
                                    totalPercentage;
                            return Expanded(
                              flex: (flex * 100).round(),
                              child: Container(
                                color: seg['color'] as Color,
                                alignment: Alignment.center,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${seg['percentage']}%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: ThemedColors.fg(Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: _accuracySegments.map((seg) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: seg['color'] as Color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            seg['label'] as String,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Speech-to-Text (LINE CHART) ──────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardHeader(
                    icon: Icons.mic,
                    iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
                    iconBg: ThemedColors.bg(const Color(0xFFEEF2FF)),
                    title: 'Speech-to-Text Performance',
                    subtitle: '7-day accuracy trend',
                    value: '96.8%',
                    valueColor: ThemedColors.bg(const Color(0xFF10B981)),
                    valueLabel: 'Current',
                    isWide: isWide,
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(builder: (context, constraints) {
                    return _SpeechLineChart(
                      data: _speechData,
                      width: constraints.maxWidth,
                    );
                  }),
                  const SizedBox(height: 8),
                  // Legend
                  Row(
                    children: [
                      _legendDot(ThemedColors.bg(const Color(0xFF10B981)), 'Accuracy'),
                      const SizedBox(width: 16),
                      _legendDot(
                          ThemedColors.bg(const Color(0xFFF59E0B)), 'Noise/Accent Failures'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _infoBox(
                    label: 'Voice notes processed today',
                    value: '8,437',
                    bg: ThemedColors.bg(const Color(0xFFF0F9FF)),
                    border: ThemedColors.bg(const Color(0xFFBAE6FD)),
                    valueColor: ThemedColors.bg(const Color(0xFF0284C7)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Recommender Model ────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardHeader(
                    icon: Icons.track_changes,
                    iconColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
                    iconBg: ThemedColors.bg(const Color(0xFFF3E8FF)),
                    title: 'Recommender Model Accuracy',
                    subtitle: 'Engagement by dyslexia profile',
                    value: '82.5%',
                    valueColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
                    valueLabel: 'Avg Engagement',
                    isWide: isWide,
                  ),
                  const SizedBox(height: 16),
                  ..._dyslexiaProfiles.map((profile) {
                    final int eng = (profile['engagement'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                            children: [
                              Text(profile['profile'] as String,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: ThemedColors.fg(const Color(0xFF333333)))),
                              Text('$eng%',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _engagementColor(eng))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              height: 26,
                              child: Stack(
                                children: [
                                  Container(
                                      color: ThemedColors.bg(const Color(0xFFF3F4F6))),
                                  FractionallySizedBox(
                                    widthFactor: eng / 100,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: eng >= 85
                                              ? [
                                            ThemedColors.bg(const Color(0xFF10B981)),
                                            ThemedColors.bg(const Color(0xFF34D399))
                                          ]
                                              : eng >= 70
                                              ? [
                                            const Color(
                                                0xFFF59E0B),
                                            const Color(
                                                0xFFFBBF24)
                                          ]
                                              : [
                                            const Color(
                                                0xFFEF4444),
                                            const Color(
                                                0xFFF87171)
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Center(
                                    child: Text(
                                      _engagementLabel(eng),
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: ThemedColors.fg(Colors.white)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: hasLowEngagement
                          ? ThemedColors.bg(const Color(0xFFFEF2F2))
                          : ThemedColors.bg(const Color(0xFFF0FDF4)),
                      border: Border.all(
                          color: hasLowEngagement
                              ? ThemedColors.line(const Color(0xFFFCA5A5))
                              : ThemedColors.line(const Color(0xFFBBF7D0))),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      hasLowEngagement
                          ? '⚠️ Action Required: Low engagement profiles need model retraining'
                          : '✓ All profiles performing within acceptable range',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Latency & Cost ───────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardHeader(
                    icon: Icons.access_time,
                    iconColor: ThemedColors.bg(const Color(0xFFF59E0B)),
                    iconBg: ThemedColors.bg(const Color(0xFFFEF3C7)),
                    title: 'Latency & Cost Metrics',
                    subtitle: 'Operational efficiency',
                    isWide: isWide,
                  ),
                  const SizedBox(height: 16),
                  _latencyRow('API Response Time', 145, 500, 'ms',
                      ThemedColors.bg(const Color(0xFF6366F1))),
                  _latencyRow('Database Query', 42, 200, 'ms',
                      ThemedColors.bg(const Color(0xFF8B5CF6))),
                  _latencyRow('Daily Cost', 127, 200, '\$',
                      ThemedColors.bg(const Color(0xFF10B981))),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _infoBox(
                          label: 'Avg Response',
                          value: '145ms',
                          bg: ThemedColors.bg(const Color(0xFFF0F9FF)),
                          border: ThemedColors.bg(const Color(0xFFBAE6FD)),
                          valueColor: ThemedColors.bg(const Color(0xFF0284C7)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _infoBox(
                          label: 'Daily Cost',
                          value: '\$127/day',
                          bg: ThemedColors.bg(const Color(0xFFF0FDF4)),
                          border: ThemedColors.bg(const Color(0xFFBBF7D0)),
                          valueColor: ThemedColors.bg(const Color(0xFF059669)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Bias Indicator ───────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardHeader(
                    icon: Icons.shield,
                    iconColor: ThemedColors.bg(const Color(0xFF3B82F6)),
                    iconBg: ThemedColors.bg(const Color(0xFFDBEAFE)),
                    title: 'Bias Indicator (Safety)',
                    subtitle: 'Demographic fairness analysis',
                    value: 'Safe',
                    valueColor: ThemedColors.bg(const Color(0xFF10B981)),
                    valueLabel: 'Status',
                    isWide: isWide,
                  ),
                  const SizedBox(height: 16),
                  ..._biasData.map((d) {
                    final int score = (d['score'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 90,
                            child: Text(
                              d['demographic'] as String,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF333333))),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: score / 100,
                                minHeight: 12,
                                backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
                                valueColor:
                                AlwaysStoppedAnimation<Color>(
                                    ThemedColors.bg(const Color(0xFF6366F1))),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('$score%',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ThemedColors.fg(const Color(0xFF6366F1)))),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: minBiasScore < 85
                          ? ThemedColors.bg(const Color(0xFFFEF2F2))
                          : ThemedColors.bg(const Color(0xFFF0FDF4)),
                      border: Border.all(
                          color: minBiasScore < 85
                              ? ThemedColors.line(const Color(0xFFFCA5A5))
                              : ThemedColors.line(const Color(0xFFBBF7D0))),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      minBiasScore < 85
                          ? '⚠️ Bias detected: Non-Native accent performance needs attention'
                          : '✓ No significant bias detected across demographics',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Action Buttons ───────────────────────────────
            _buildActionButton(
              label:
              _isRunningTest ? 'Running Test...' : 'Run Accuracy Test',
              icon: _isRunningTest ? Icons.refresh : Icons.play_arrow,
              spinning: _isRunningTest,
              gradientColors: _isRunningTest
                  ? [ThemedColors.fg(const Color(0xFF9CA3AF)), ThemedColors.fg(const Color(0xFF6B7280))]
                  : [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
              shadowColor: ThemedColors.bg(const Color(0xFF6366F1)),
              onTap: _isRunningTest ? null : _handleRunTest,
            ),
            const SizedBox(height: 12),
            _buildActionButton(
              label: _isRetraining
                  ? 'Retraining Model...'
                  : 'Retrain Recommender Model',
              icon: _isRetraining ? Icons.refresh : Icons.psychology,
              spinning: _isRetraining,
              gradientColors: _isRetraining
                  ? [ThemedColors.fg(const Color(0xFF9CA3AF)), ThemedColors.fg(const Color(0xFF6B7280))]
                  : [ThemedColors.bg(const Color(0xFFF59E0B)), ThemedColors.bg(const Color(0xFFEF4444))],
              shadowColor: ThemedColors.bg(const Color(0xFFF59E0B)),
              onTap: _isRetraining ? null : _handleRetrain,
            ),
            const SizedBox(height: 20),

            // ── Quick Stats ──────────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📊 Quick Stats',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 12),
                  _statRow('Models Active', '12', ThemedColors.bg(const Color(0xFF10B981))),
                  _statRow(
                      'API Calls Today', '247K', ThemedColors.bg(const Color(0xFF6366F1))),
                  _statRow('Error Rate', '0.3%', ThemedColors.bg(const Color(0xFFEF4444))),
                  _statRow('Uptime', '99.9%', ThemedColors.bg(const Color(0xFF10B981))),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── AI Alerts ────────────────────────────────────
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('🚨 AI Alerts & Events',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(const Color(0xFF333333)))),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_aiAlerts.where((a) => a['severity'] == 'critical').length} Critical',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(const Color(0xFFDC2626))),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ..._aiAlerts.map((alert) {
                    final config =
                    _severityConfig(alert['severity'] as String);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: config['bg'] as Color,
                          border: Border.all(
                              color: config['border'] as Color, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(config['icon'] as IconData,
                                color: config['color'] as Color, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          alert['model'] as String,
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: ThemedColors.fg(const Color(0xFF333333))),
                                        ),
                                      ),
                                      Container(
                                        padding:
                                        const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2),
                                        decoration: BoxDecoration(
                                          color: config['color'] as Color,
                                          borderRadius:
                                          BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          alert['change'] as String,
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: ThemedColors.fg(Colors.white)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(alert['message'] as String,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: ThemedColors.fg(const Color(0xFF6B7280)))),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(alert['timestamp'] as String,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                                              fontWeight:
                                              FontWeight.w600)),
                                      Container(
                                        padding:
                                        const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2),
                                        decoration: BoxDecoration(
                                          color: ThemedColors.bg(Colors.white),
                                          borderRadius:
                                          BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          alert['metric'] as String,
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: config['color']
                                              as Color),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────

  Widget _buildCard({required Widget child, Border? border}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: border,
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(const Color(0x14000000)),
              blurRadius: 16,
              offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }

  Widget _cardHeader({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    String? value,
    Color? valueColor,
    String? valueLabel,
    required bool isWide,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: iconBg, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: isWide ? 16 : 14,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              Text(subtitle,
                  style: TextStyle(
                      fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ),
        if (value != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: isWide ? 20 : 17,
                      fontWeight: FontWeight.w800,
                      color: valueColor ?? ThemedColors.fg(const Color(0xFF333333)))),
              if (valueLabel != null)
                Text(valueLabel,
                    style: TextStyle(
                        fontSize: 10, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
          width: 10,
          height: 10,
          decoration:
          BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Text(label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ThemedColors.fg(const Color(0xFF333333)))),
    ],
  );

  Widget _infoBox({
    required String label,
    required String value,
    required Color bg,
    required Color border,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF6B7280)))),
          ),
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: valueColor)),
        ],
      ),
    );
  }

  Widget _latencyRow(
      String label, int value, int max, String unit, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              Text('$value$unit',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value / max,
              minHeight: 10,
              backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
          Text(value,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color)),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required bool spinning,
    required List<Color> gradientColors,
    required Color shadowColor,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradientColors),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: shadowColor.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 6)),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            spinning
                ? _SpinningIcon(icon: icon)
                : Icon(icon, color: ThemedColors.fg(Colors.white), size: 20),
            const SizedBox(width: 10),
            Text(label,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Colors.white))),
          ],
        ),
      ),
    );
  }
}

// ── Speech Line Chart ─────────────────────────────────────────────────────────

class _SpeechLineChart extends StatefulWidget {
  final List<Map<String, dynamic>> data;
  final double width;
  const _SpeechLineChart({required this.data, required this.width});

  @override
  State<_SpeechLineChart> createState() => _SpeechLineChartState();
}

class _SpeechLineChartState extends State<_SpeechLineChart> {
  int? _tappedIndex;

  @override
  Widget build(BuildContext context) {
    const chartH = 180.0;
    const padL = 36.0;
    const padB = 24.0;
    const padT = 10.0;
    const totalH = chartH + padB + padT;

    return GestureDetector(
      onTapUp: (d) {
        final dx = d.localPosition.dx - padL;
        final step =
            (widget.width - padL) / (widget.data.length - 1);
        final idx = (dx / step).round().clamp(0, widget.data.length - 1);
        setState(() => _tappedIndex = _tappedIndex == idx ? null : idx);
      },
      child: SizedBox(
        height: totalH,
        width: widget.width,
        child: Stack(
          children: [
            CustomPaint(
              size: Size(widget.width, totalH),
              painter: _SpeechChartPainter(
                data: widget.data,
                hoveredIndex: _tappedIndex,
                padL: padL,
                padB: padB,
                padT: padT,
                chartH: chartH,
              ),
            ),
            if (_tappedIndex != null)
              _buildTooltip(_tappedIndex!, padL, chartH, padT),
          ],
        ),
      ),
    );
  }

  Widget _buildTooltip(
      int idx, double padL, double chartH, double padT) {
    final d = widget.data[idx];
    final step = (widget.width - padL) / (widget.data.length - 1);
    final x = padL + idx * step;
    final acc = d['accuracy'] as double;
    final fail = d['failures'] as double;

    // Position tooltip left or right depending on space
    final showLeft = x > widget.width / 2;
    double left = showLeft ? x - 160 : x + 10;
    left = left.clamp(0, widget.width - 160);

    return Positioned(
      left: left,
      top: 10,
      child: Container(
        width: 155,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
          boxShadow: [
            BoxShadow(
                color: ThemedColors.bg(const Color(0x18000000)),
                blurRadius: 12,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(d['day'] as String,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 6),
            Row(children: [
              Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFF10B981)), shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('Accuracy : ${acc.toStringAsFixed(1)}%',
                  style: TextStyle(
                      fontSize: 12, color: ThemedColors.fg(const Color(0xFF10B981)),
                      fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFF59E0B)), shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                    'Noise/Accent Failures : ${fail.toStringAsFixed(1)}%',
                    style: TextStyle(
                        fontSize: 11, color: ThemedColors.fg(const Color(0xFFF59E0B)),
                        fontWeight: FontWeight.w600)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _SpeechChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> data;
  final int? hoveredIndex;
  final double padL, padB, padT, chartH;

  _SpeechChartPainter({
    required this.data,
    required this.hoveredIndex,
    required this.padL,
    required this.padB,
    required this.padT,
    required this.chartH,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - padL;
    final step = w / (data.length - 1);

    // Y range
    const minAcc = 80.0;
    const maxAcc = 100.0;
    const minFail = 0.0;
    const maxFail = 10.0;

    double accY(double v) =>
        padT + chartH - ((v - minAcc) / (maxAcc - minAcc)) * chartH;
    double failY(double v) =>
        padT + chartH - ((v - minFail) / (maxFail - minFail)) * chartH;
    double xOf(int i) => padL + i * step;

    // Grid
    final gridPaint = Paint()
      ..color = ThemedColors.bg(const Color(0xFFE5E7EB))
      ..strokeWidth = 1;
    for (int i = 0; i <= 4; i++) {
      final y = padT + (chartH / 4) * i;
      canvas.drawLine(Offset(padL, y), Offset(size.width, y), gridPaint);
      // Y label
      final val = (maxAcc - (maxAcc - minAcc) / 4 * i).round();
      _drawText(canvas, '$val', Offset(0, y - 6),
          ThemedColors.fg(const Color(0xFF9CA3AF)), 9);
    }

    // X labels
    for (int i = 0; i < data.length; i++) {
      _drawText(canvas, data[i]['day'] as String,
          Offset(xOf(i) - 10, padT + chartH + 6),
          ThemedColors.fg(const Color(0xFF6B7280)), 10);
    }

    // Accuracy line
    final accPaint = Paint()
      ..color = ThemedColors.bg(const Color(0xFF10B981))
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final accPath = Path();
    for (int i = 0; i < data.length; i++) {
      final p = Offset(xOf(i), accY(data[i]['accuracy'] as double));
      i == 0 ? accPath.moveTo(p.dx, p.dy) : accPath.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(accPath, accPaint);

    // Failures line
    final failPaint = Paint()
      ..color = ThemedColors.bg(const Color(0xFFF59E0B))
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final failPath = Path();
    for (int i = 0; i < data.length; i++) {
      final p = Offset(xOf(i), failY(data[i]['failures'] as double));
      i == 0 ? failPath.moveTo(p.dx, p.dy) : failPath.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(failPath, failPaint);

    // Dots
    for (int i = 0; i < data.length; i++) {
      final isHovered = hoveredIndex == i;
      final r = isHovered ? 6.0 : 4.0;

      // Accuracy dot
      canvas.drawCircle(
        Offset(xOf(i), accY(data[i]['accuracy'] as double)),
        r,
        Paint()..color = ThemedColors.bg(const Color(0xFF10B981)),
      );
      // Failures dot
      canvas.drawCircle(
        Offset(xOf(i), failY(data[i]['failures'] as double)),
        r,
        Paint()..color = ThemedColors.bg(const Color(0xFFF59E0B)),
      );

      // Vertical tap line
      if (isHovered) {
        canvas.drawLine(
          Offset(xOf(i), padT),
          Offset(xOf(i), padT + chartH),
          Paint()
            ..color = ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.3)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
        );
      }
    }
  }

  void _drawText(
      Canvas canvas, String text, Offset offset, Color color, double size) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontSize: size,
              color: color,
              fontWeight: FontWeight.w500)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_SpeechChartPainter old) =>
      old.hoveredIndex != hoveredIndex || old.data != data;
}

// ── Spinning Icon ─────────────────────────────────────────────────────────────

class _SpinningIcon extends StatefulWidget {
  final IconData icon;
  const _SpinningIcon({required this.icon});

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 1))
      ..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _ctrl,
      child: Icon(widget.icon, color: ThemedColors.fg(Colors.white), size: 20),
    );
  }
}