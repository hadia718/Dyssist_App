// lib/screens/assesment/ran_results_widget.dart
// Full results view for the RAN quick-naming assessment.

import 'package:flutter/material.dart';
import '../../services/ran_api_service.dart';
import '../../services/report_service.dart';

class RanResultsWidget extends StatefulWidget {
  final RanResult result;
  final String? childName;
  final int? childAge;
  final VoidCallback onComplete;

  const RanResultsWidget({
    super.key,
    required this.result,
    this.childName,
    this.childAge,
    required this.onComplete,
  });

  @override
  State<RanResultsWidget> createState() => _RanResultsWidgetState();
}

class _RanResultsWidgetState extends State<RanResultsWidget> {
  bool _isGenerating = false;

  Future<void> _handleDownload() async {
    setState(() => _isGenerating = true);
    try {
      final bytes = await reportService.generateRanReport(
        childName: widget.childName ?? 'Child',
        childAge:  widget.childAge,
        result:    widget.result,
      );
      final saved = await reportService.downloadReport(bytes, widget.childName ?? 'child');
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

  // ── Colour helpers (kept as instance methods) ─────────────────────────────

  static const Map<String, Color> _colorMap = {
    'red':    Color(0xFFE74C3C),
    'blue':   Color(0xFF2980B9),
    'green':  Color(0xFF27AE60),
    'yellow': Color(0xFFF1C40F),
    'orange': Color(0xFFE67E22),
    'purple': Color(0xFF8E44AD),
    'pink':   Color(0xFFE91E8C),
    'black':  Color(0xFF2C2C2C),
    'white':  Color(0xFFEEEEEE),
    'brown':  Color(0xFF795548),
  };

  Color _hex(String hex) {
    final v = hex.replaceAll('#', '');
    return Color(int.parse('FF$v', radix: 16));
  }

  Color _colorFor(String name) => _colorMap[name] ?? const Color(0xFF777777);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _scoreRow(),
          const SizedBox(height: 16),
          _sectionCard('🎯 Per-Item Results', _itemTable()),
          const SizedBox(height: 12),
          _sectionCard('⏱️ Timing', _timingContent()),
          const SizedBox(height: 12),
          _sectionCard('🏷️ Error Breakdown', _errorContent()),
          const SizedBox(height: 12),
          _sectionCard('📊 Age Norm (Age ${widget.result.studentAge})', _normContent()),
          const SizedBox(height: 12),
          _sectionCard('🧮 Score Breakdown', _scoreBreakdown()),
          const SizedBox(height: 24),
          _downloadButton(),
          const SizedBox(height: 12),
          _continueButton(),
        ],
      ),
    );
  }

  // ── Score row ───────────────────────────────────────────────────────────────

  Widget _scoreRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _scoreCircle(
          '${widget.result.accuracyCount}/5',
          'Accuracy',
          widget.result.accuracyCount == 5
              ? const Color(0xFF27AE60)
              : widget.result.accuracyCount >= 3
                  ? const Color(0xFFE67E22)
                  : const Color(0xFFE74C3C),
        ),
        _scoreCircle(
          widget.result.namingTimeS != null ? '${widget.result.namingTimeS!.toStringAsFixed(1)}s' : '—',
          'Naming Time',
          const Color(0xFF2C3E50),
        ),
        _ranScoreBadge(),
      ],
    );
  }

  Widget _scoreCircle(String value, String label, Color color) {
    return Column(children: [
      Container(
        width: 76, height: 76,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(value,
            style: TextStyle(
              color: color == const Color(0xFFF1C40F) ? Colors.black87 : Colors.white,
              fontSize: value.length > 4 ? 16 : 20,
              fontWeight: FontWeight.w700,
            )),
      ),
      const SizedBox(height: 4),
      Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
    ]);
  }

  Widget _ranScoreBadge() {
    final color = _hex(widget.result.riskColor);
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Text('${widget.result.ranScore}',
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const Text('RAN Score', style: TextStyle(color: Colors.white70, fontSize: 10)),
        ]),
      ),
      const SizedBox(height: 4),
      Text(widget.result.riskLevel, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    ]);
  }

  // ── Per-item table ──────────────────────────────────────────────────────────

  Widget _itemTable() {
    return Column(
      children: widget.result.itemResults.map((item) => _itemRow(item)).toList(),
    );
  }

  Widget _itemRow(RanItemResult item) {
    final bg = item.correct
        ? const Color(0xFF27AE60).withValues(alpha: 0.08)
        : const Color(0xFFE74C3C).withValues(alpha: 0.08);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        SizedBox(
          width: 28,
          child: Text('#${item.position}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ),
        _colorChip(item.expected),
        const Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF9CA3AF)),
        _colorChip(item.spoken),
        const Spacer(),
        _errorBadge(item.errorType),
        if (item.hesitation) ...[
          const SizedBox(width: 4),
          const Text('🔶', style: TextStyle(fontSize: 12)),
        ],
      ]),
    );
  }

  Widget _colorChip(String colorName) {
    final bg = _colorFor(colorName);
    final fg = (colorName == 'yellow' || colorName == 'white')
        ? Colors.black87
        : Colors.white;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(colorName.toUpperCase(),
          style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  Widget _errorBadge(String type) {
    final colors = {
      'correct':       const Color(0xFF27AE60),
      'substitution':  const Color(0xFFE67E22),
      'omission':      const Color(0xFF8E44AD),
      'intrusion':     const Color(0xFFC0392B),
      'perseveration': const Color(0xFF2C3E50),
    };
    final c = colors[type] ?? const Color(0xFF6B7280);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5)),
      child: Text(
        type == 'correct' ? '✓ correct' : type,
        style: const TextStyle(color: Colors.white, fontSize: 10),
      ),
    );
  }

  // ── Timing ──────────────────────────────────────────────────────────────────

  Widget _timingContent() {
    return Wrap(spacing: 20, runSpacing: 8, children: [
      _stat('Mean pause', widget.result.meanPauseMs != null ? '${widget.result.meanPauseMs}ms' : '—'),
      _stat('Mean articulation', widget.result.meanArticMs != null ? '${widget.result.meanArticMs}ms' : '—'),
      _stat('Hesitations',
          widget.result.hesitationCount > 0 ? '⚠️ ${widget.result.hesitationCount}' : '0',
          valueColor: widget.result.hesitationCount > 0 ? const Color(0xFFE74C3C) : const Color(0xFF27AE60)),
    ]);
  }

  // ── Error breakdown ─────────────────────────────────────────────────────────

  Widget _errorContent() {
    final e = widget.result.errorTypes;
    return Wrap(spacing: 20, runSpacing: 8, children: [
      _stat('Substitutions',  '${e['substitution'] ?? 0}'),
      _stat('Omissions',      '${e['omission'] ?? 0}'),
      _stat('Intrusions',     '${e['intrusion'] ?? 0}'),
      _stat('Perseverations', '${e['perseveration'] ?? 0}'),
    ]);
  }

  // ── Age norm ────────────────────────────────────────────────────────────────

  Widget _normContent() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.result.normLowerS != null)
        _stat('Expected range', '${widget.result.normLowerS}s – ${widget.result.normUpperS}s'),
      const SizedBox(height: 4),
      if (widget.result.namingTimeS != null)
        _stat('Student time', '${widget.result.namingTimeS!.toStringAsFixed(2)}s'),
      const SizedBox(height: 4),
      if (widget.result.zScore != null)
        _stat('z-score', '${widget.result.zScore}'),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: _hex(widget.result.normColor).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _hex(widget.result.normColor), width: 1),
        ),
        child: Text(widget.result.normStatus,
            style: TextStyle(color: _hex(widget.result.normColor), fontWeight: FontWeight.w600, fontSize: 13)),
      ),
    ]);
  }

  // ── Score breakdown ─────────────────────────────────────────────────────────

  Widget _scoreBreakdown() {
    return Column(children: [
      Wrap(spacing: 20, runSpacing: 8, children: [
        _stat('Accuracy (max 40)',      '${widget.result.accuracyPts}'),
        _stat('Speed vs norm (max 30)', '${widget.result.speedPts}'),
        _stat('Hesitations (max 15)',   '${widget.result.hesitPts}'),
        _stat('Error pattern (max 15)', '${widget.result.errorPts}'),
      ]),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: widget.result.ranScore / 100,
          minHeight: 10,
          backgroundColor: const Color(0xFFE5E7EB),
          valueColor: AlwaysStoppedAnimation<Color>(_hex(widget.result.riskColor)),
        ),
      ),
      const SizedBox(height: 8),
      Text('Total: ${widget.result.ranScore}/100 — ${widget.result.riskLevel}',
          style: TextStyle(
              color: _hex(widget.result.riskColor),
              fontWeight: FontWeight.w700,
              fontSize: 14)),
    ]);
  }

  // ── Buttons ──────────────────────────────────────────────────────────────────

  Widget _downloadButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: _isGenerating ? null : _handleDownload,
        icon: _isGenerating
            ? const SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
              )
            : const Icon(Icons.download_rounded, color: Colors.white),
        label: Text(
          _isGenerating ? 'Generating…' : 'Download Report (PDF)',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  Widget _continueButton() {
    return OutlinedButton(
      onPressed: widget.onComplete,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        side: const BorderSide(color: Color(0xFF6366F1), width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: const Text(
        'Continue',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF6366F1)),
      ),
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  Widget _sectionCard(String title, Widget content) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x10000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
        const SizedBox(height: 12),
        content,
      ]),
    );
  }

  Widget _stat(String label, String value, {Color? valueColor}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
      Text(value,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor ?? const Color(0xFF111827))),
    ]);
  }
}

