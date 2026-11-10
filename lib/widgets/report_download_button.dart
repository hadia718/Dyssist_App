import 'package:flutter/material.dart';

import '../services/activity_report.dart';

/// "Download report": builds the full activity report PDF.
///
/// Either from a report already in hand (an "assignment completed"
/// notification carries one) or, with [ReportDownloadButton.load], from a
/// loader run when tapped (activity history rows).
class ReportDownloadButton extends StatefulWidget {
  final ActivityReportData? report;
  final Future<ActivityReportData?> Function()? loader;
  final bool compact;

  /// Just the PDF icon, for the end of a list row.
  final bool iconOnly;

  const ReportDownloadButton({
    super.key,
    required ActivityReportData this.report,
    this.compact = false,
  })  : loader = null,
        iconOnly = false;

  const ReportDownloadButton.load({
    super.key,
    required Future<ActivityReportData?> Function() this.loader,
    this.iconOnly = true,
  })  : report = null,
        compact = true;

  @override
  State<ReportDownloadButton> createState() => _ReportDownloadButtonState();
}

class _ReportDownloadButtonState extends State<ReportDownloadButton> {
  static const _accent = Color(0xFF6366F1);
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final report = widget.report ?? await widget.loader!();
      if (report == null) {
        _toast('This report isn\'t available.');
        return;
      }
      final saved = await report.download();
      if (saved != null) _toast(saved);
    } catch (e) {
      debugPrint('[ReportDownloadButton] $e');
      _toast('Could not create the report. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.iconOnly) {
      return IconButton(
        tooltip: 'Download report',
        onPressed: _busy ? null : _download,
        icon: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.picture_as_pdf_outlined, color: _accent),
      );
    }
    return OutlinedButton.icon(
      onPressed: _busy ? null : _download,
      icon: _busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
      label: Text(_busy ? 'Generating…' : 'Download report'),
      style: OutlinedButton.styleFrom(
        foregroundColor: _accent,
        side: const BorderSide(color: _accent, width: 1.5),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: widget.compact ? 6 : 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
