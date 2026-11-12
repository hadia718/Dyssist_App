import 'package:flutter/material.dart';

import '../screens/shared/activity_report_screen.dart';
import '../screens/shared/report_pdf_preview_screen.dart';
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
      final bytes = await report.buildPdf();
      if (!mounted) return;
      // Show the PDF in the app first (readable on every device), with
      // save, share and print from there.
      await ReportPdfPreviewScreen.open(
        context,
        bytes: bytes,
        fileName: report.fileName,
        title: '${report.childName} · ${report.activityName}',
      );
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

/// "View report" (the full report on screen) followed by "Download report"
/// (the PDF), for parents and teachers. As icons at the end of a list row,
/// or as two buttons on a notification.
class ReportActions extends StatefulWidget {
  final ActivityReportData? report;
  final Future<ActivityReportData?> Function()? loader;
  final bool iconsOnly;

  const ReportActions({super.key, required ActivityReportData this.report})
      : loader = null,
        iconsOnly = false;

  const ReportActions.load({
    super.key,
    required Future<ActivityReportData?> Function() this.loader,
    this.iconsOnly = true,
  }) : report = null;

  @override
  State<ReportActions> createState() => _ReportActionsState();
}

class _ReportActionsState extends State<ReportActions> {
  static const _accent = Color(0xFF6366F1);
  Future<ActivityReportData?>? _loading;
  bool _opening = false;

  /// Loads the report once; View and Download share it.
  Future<ActivityReportData?> _report() =>
      widget.report != null ? Future.value(widget.report) : (_loading ??= widget.loader!());

  Future<void> _view() async {
    setState(() => _opening = true);
    try {
      final report = await _report();
      if (!mounted) return;
      if (report == null) {
        _loading = null; // allow a retry
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This report isn\'t available.')));
        return;
      }
      await ActivityReportScreen.open(context, report);
    } catch (e) {
      _loading = null;
      debugPrint('[ReportActions] $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open the report. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spinner = const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
    if (widget.iconsOnly) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'View report',
            onPressed: _opening ? null : _view,
            icon: _opening ? spinner : const Icon(Icons.visibility_outlined, color: _accent),
          ),
          ReportDownloadButton.load(loader: _report),
        ],
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _opening ? null : _view,
          icon: _opening ? spinner : const Icon(Icons.visibility_outlined, size: 18),
          label: const Text('View report'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _accent,
            side: const BorderSide(color: _accent, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        ReportDownloadButton(report: widget.report!, compact: true),
      ],
    );
  }
}
