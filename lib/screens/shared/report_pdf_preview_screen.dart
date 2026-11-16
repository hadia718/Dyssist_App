// lib/screens/shared/report_pdf_preview_screen.dart
//
// Shows a report PDF inside the app before it is saved, so it can always be
// read — on Android, iOS, web and desktop — without depending on the
// device's own PDF viewer. From here it can be saved, shared or printed.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../services/report_saver.dart';

class ReportPdfPreviewScreen extends StatelessWidget {
  final Uint8List bytes;
  final String fileName;
  final String title;

  const ReportPdfPreviewScreen({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.title,
  });

  static Future<void> open(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
    required String title,
  }) =>
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReportPdfPreviewScreen(bytes: bytes, fileName: fileName, title: title),
      ));

  static const _ink = Color(0xFF1F2937);

  Future<void> _save(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final msg = await ReportSaver.save(bytes, fileName);
      if (msg != null) messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      debugPrint('[ReportPdfPreview] $e');
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not save the report. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Save PDF',
            icon: const Icon(Icons.download_outlined),
            onPressed: () => _save(context),
          ),
        ],
      ),
      body: PdfPreview(
        build: (_) async => bytes,
        pdfFileName: fileName,
        allowSharing: true,
        allowPrinting: true,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        loadingWidget: const Center(child: CircularProgressIndicator()),
        onError: (context, error) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('This report could not be shown. Use the download button to save it.',
                textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
