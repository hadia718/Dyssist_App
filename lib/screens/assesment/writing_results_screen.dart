// lib/screens/assesment/writing_results_screen.dart
//
// Writing Quest — Results & PDF download screen.
// Modeled on assessment_complete_screen.dart. Shows the top factors behind the score
// (model v2 returns the most influential factors, so the list is driven by the response).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/writing_api_service.dart';
import '../../services/report_service.dart';
import '../../providers/companion_controller.dart';

class WritingResultsScreen extends StatefulWidget {
  final WritingResult result;
  final String? childName;
  final int? childAge;
  final VoidCallback onComplete;

  const WritingResultsScreen({
    super.key,
    required this.result,
    required this.onComplete,
    this.childName,
    this.childAge,
  });

  @override
  State<WritingResultsScreen> createState() => _WritingResultsScreenState();
}

class _WritingResultsScreenState extends State<WritingResultsScreen>
    with SingleTickerProviderStateMixin {
  bool _isGenerating = false;
  late AnimationController _entryCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  // Features to display = whatever the backend returned, in the order it returned them
  // (most influential first).
  List<String> get _featureOrder => widget.result.featureMeta.keys.toList();

  // Backend sends a Material icon name per feature (meta.icon).
  static const _iconByName = <String, IconData>{
    'height':                 Icons.height_rounded,
    'straighten':             Icons.straighten_rounded,
    'linear_scale':           Icons.linear_scale_rounded,
    'format_line_spacing':    Icons.format_line_spacing_rounded,
    'space_bar':              Icons.space_bar_rounded,
    'layers':                 Icons.layers_rounded,
    'text_rotation_none':     Icons.text_rotation_none_rounded,
    'edit':                   Icons.edit_rounded,
    'adjust':                 Icons.adjust_rounded,
    'broken_image':           Icons.broken_image_outlined,
    'density_medium':         Icons.density_medium_rounded,
    'cleaning_services':      Icons.cleaning_services_rounded,
    'format_indent_increase': Icons.format_indent_increase_rounded,
    'spellcheck':             Icons.spellcheck_rounded,
    'remove_circle_outline':  Icons.remove_circle_outline_rounded,
    'add_circle_outline':     Icons.add_circle_outline_rounded,
    'compare_arrows':         Icons.compare_arrows_rounded,
    'swap_horiz':             Icons.swap_horiz_rounded,
    'text_fields':            Icons.text_fields_rounded,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CompanionController>().updateScreenContext({
          'screen': 'writing_results',
          'description': 'Child just finished the Writing Quest and is '
              'viewing their handwriting results breakdown.',
        });
      }
    });

    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
    _fadeAnim = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    super.dispose();
  }

  // ── Colours ───────────────────────────────────────────────────

  Color get _riskColor {
    final h = widget.result.riskColor;
    try {
      return Color(int.parse(h.replaceFirst('#', '0xFF')));
    } catch (_) {
      return const Color(0xFF27AE60);
    }
  }

  // FIX: Added 0.1 for a subtle tinted background
  Color get _riskBg => _riskColor.withValues(alpha: 0.1);

  // ── PDF download ──────────────────────────────────────────────

  Future<void> _handleDownload() async {
    setState(() => _isGenerating = true);
    try {
      final bytes = await reportService.generateWritingReport(
        childName:  widget.childName ?? 'Child',
        childAge:   widget.childAge,
        result:     widget.result,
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

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        widget.onComplete();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildTopBar()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      const SizedBox(height: 20),
                      _buildHeroCard(),
                      const SizedBox(height: 20),
                      _buildSummaryCard(),
                      const SizedBox(height: 20),
                      _buildFeatureBreakdown(),
                      const SizedBox(height: 20),
                      if ((widget.result.transcriptWritten ?? '').trim().isNotEmpty) ...[
                        _buildTranscriptCard(),
                        const SizedBox(height: 20),
                      ],
                      _buildWhatThisMeans(),
                      const SizedBox(height: 20),
                      if (widget.result.imageQuality != 'good')
                        _buildQualityWarning(),
                      if (widget.result.imageQuality != 'good')
                        const SizedBox(height: 16),
                      _buildDownloadButton(),
                      const SizedBox(height: 12),
                      _buildHomeButton(),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────

  Widget _buildTopBar() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  onPressed: widget.onComplete,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: Color(0xFF6366F1)),
                ),
                const Expanded(
                  child: Text(
                    'Writing Analysis 📊',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),
        ],
      ),
    );
  }

  // ── Hero result card ──────────────────────────────────────────

  Widget _buildHeroCard() {
    final pct = (widget.result.dyslexiaProbability * 100).round();
    final riskEmoji = widget.result.prediction == 'dyslexic' ? '🔴' : '🟢';

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            // FIX: Added 0.08 for a soft, professional shadow
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          const Text('📋', style: TextStyle(fontSize: 52)),
          const SizedBox(height: 16),
          Text(
            widget.childName != null
                ? '${widget.childName}\'s Writing'
                : 'Writing Assessment',
            style: const TextStyle(
              fontSize: 14, color: Color(0xFF9CA3AF), fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          // Probability ring-style display
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: pct.toDouble()),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOut,
            builder: (_, v, __) => Text(
              '${v.round()}%',
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w900,
                color: _riskColor,
              ),
            ),
          ),
          const Text(
            'Dyslexia Probability',
            style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: _riskBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$riskEmoji  ${widget.result.riskLevel}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _riskColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Summary card ──────────────────────────────────────────────

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _riskBg,
        borderRadius: BorderRadius.circular(16),
        // FIX: Added 0.3 for a subtle border opacity
        border: Border.all(color: _riskColor.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: _riskColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.result.summary,
              style: TextStyle(
                fontSize: 14,
                color: _riskColor,
                height: 1.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Feature breakdown ─────────────────────────────────────────

  int get _shownFlagged =>
      _featureOrder.where((k) => widget.result.featureFlags[k] ?? false).length;

  Widget _buildFeatureBreakdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Top Factors',
              style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF333333),
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$_shownFlagged/${_featureOrder.length} flagged',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _shownFlagged >= 4
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF6B7280),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._featureOrder.map((key) => _buildFeatureCard(key)),
      ],
    );
  }

  Widget _buildFeatureCard(String key) {
    final value    = widget.result.features[key] ?? 0.0;
    final flagged  = widget.result.featureFlags[key] ?? false;
    final meta     = widget.result.featureMeta[key];
    final label    = meta?.label ?? key;
    final desc     = flagged
        ? (meta?.highMeans ?? '')
        : (meta?.lowMeans ?? '');
    final icon     = _iconByName[meta?.icon] ?? Icons.analytics_outlined;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          // FIX: Added 0.3 for flagged border
          color: flagged
              ? const Color(0xFFEF4444).withValues(alpha: 0.3)
              : const Color(0xFFE5E7EB),
          width: flagged ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            // FIX: Added 0.04 for card shadow
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Icon badge
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              // FIX: Added 0.15 for background tint on the icon badge
              color: flagged
                  ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                  : const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: flagged
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF10B981),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),

          // Label + description
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: flagged
                            ? const Color(0xFFFDECEA)
                            : const Color(0xFFE6F9F0),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        flagged ? '⚠️ Stood out' : '✅ Typical',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: flagged
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                // Mini bar: how strongly this factor influenced the score
                _buildFeatureBar(key, value, flagged),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureBar(String key, double value, bool flagged) {
    // Bar = how strongly this factor influenced the score (size of its push, capped at 1.0).
    final push = widget.result.contributions[key];
    final norm = push == null ? 0.0 : push.abs().clamp(0.0, 1.0).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: norm),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOut,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 7,
              backgroundColor: const Color(0xFFF3F4F6),
              valueColor: AlwaysStoppedAnimation<Color>(
                flagged ? const Color(0xFFEF4444) : const Color(0xFF10B981),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Value: ${value.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
            ),
            if (push != null)
              Text(
                'Influence: ${push >= 0 ? '+' : ''}${push.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 11, color: Color(0xFFD1D5DB)),
              ),
          ],
        ),
      ],
    );
  }

  // ── What the app read from the page ───────────────────────────

  Widget _buildTranscriptCard() {
    final written  = (widget.result.transcriptWritten ?? '').trim();
    final intended = (widget.result.transcriptIntended ?? '').trim();

    Widget line(String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF9CA3AF))),
          const SizedBox(height: 2),
          Text(text,
              style: const TextStyle(fontSize: 14, color: Color(0xFF333333), height: 1.4)),
        ],
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What the app read',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333)),
          ),
          const SizedBox(height: 12),
          line('Written', written),
          if (intended.isNotEmpty) line('Probably meant', intended),
          const Text(
            'Part of the score depends on this reading. If it looks wrong, retake the '
            'photo in better light.',
            style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF), height: 1.4),
          ),
        ],
      ),
    );
  }

  // ── What this means ───────────────────────────────────────────

  Widget _buildWhatThisMeans() {
    final isDyslexic = widget.result.prediction == 'dyslexic';
    final items = isDyslexic
        ? [
      ('📚', 'Consider a formal evaluation by a specialist'),
      ('🎯', 'Focus on multi-sensory reading and writing activities'),
      ('💪', 'With early support, children with dyslexia can thrive'),
      ('🏫', 'Talk to the school about additional accommodations'),
    ]
        : [
      ('✅', 'Handwriting patterns are within the typical range'),
      ('📝', 'Continue encouraging regular writing practice'),
      ('🔍', 'Monitor over time and re-assess if concerns arise'),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // FIX: Added 0.06 for list container shadow
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What This Means',
            style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 12),
          ...items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.$1, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.$2,
                    style: const TextStyle(
                      fontSize: 14, color: Color(0xFF4B5563), height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          )),
          const Divider(color: Color(0xFFF3F4F6)),
          const SizedBox(height: 8),
          const Text(
            '⚠️ This assessment is a screening tool, not a clinical diagnosis. Always consult a qualified specialist for a definitive evaluation.',
            style: TextStyle(
              fontSize: 12, color: Color(0xFF9CA3AF), height: 1.5, fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  // ── Image quality warning ─────────────────────────────────────

  Widget _buildQualityWarning() {
    const msgs = {
      'blurry':    'The image appears blurry. For best accuracy, re-take with a steady hand in good light.',
      'too_dark':  'The image is too dark. Re-take in better lighting for more accurate results.',
      'too_light': 'The image is overexposed. Re-take in softer, indirect light.',
      'unreadable': 'The image could not be processed. Please try again with a clearer photo.',
    };
    final msg = msgs[widget.result.imageQuality] ?? 'Image quality may affect accuracy.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(12),
        // FIX: Added 0.4 for warning border
        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFF59E0B), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '⚠️ Image Quality: $msg',
              style: const TextStyle(
                fontSize: 13, color: Color(0xFF92400E), height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Buttons ───────────────────────────────────────────────────

  Widget _buildDownloadButton() {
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
            // FIX: Added 0.3 for a glowing button shadow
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
          child: CircularProgressIndicator(
              color: Colors.white, strokeWidth: 2),
        )
            : const Icon(Icons.download_rounded, color: Colors.white),
        label: Text(
          _isGenerating ? 'Generating…' : 'Download Report (PDF)',
          style: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white,
          ),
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

  Widget _buildHomeButton() {
    return OutlinedButton(
      onPressed: widget.onComplete,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        side: const BorderSide(color: Color(0xFF6366F1), width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: const Text(
        'Return Home',
        style: TextStyle(
          fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF6366F1),
        ),
      ),
    );
  }
}