// lib/services/report_saver.dart
//
// Saves a generated PDF as a real file instead of opening it in a viewer:
//
//  * Android / iOS   the share sheet with a real PDF, so the parent or teacher
//                    picks where it goes (e.g. Downloads, Files, Drive)
//  * Windows / macOS / Linux   straight into the Downloads folder
//  * Web             a normal browser download
//
// Returns a short message for a snack bar, or null if the user cancelled.

import 'dart:typed_data';

import 'report_saver_io.dart' if (dart.library.js_interop) 'report_saver_web.dart'
    as impl;

class ReportSaver {
  ReportSaver._();

  static Future<String?> save(Uint8List bytes, String fileName) =>
      impl.saveReport(bytes, fileName.endsWith('.pdf') ? fileName : '$fileName.pdf');
}
