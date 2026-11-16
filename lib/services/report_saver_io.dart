import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

Future<String?> saveReport(Uint8List bytes, String fileName) async {
  if (Platform.isAndroid || Platform.isIOS) {
    // The system share sheet, sent as a real application/pdf file, so it can
    // be saved to Files / Downloads / Drive and opened by any PDF viewer.
    // (file_picker's save dialog stored it with no type on Android, which
    // showed "No preview available".)
    final shared = await Printing.sharePdf(bytes: bytes, filename: fileName);
    return shared ? 'Report ready ✓' : null;
  }

  final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final base = p.basenameWithoutExtension(fileName);
  var file = File(p.join(dir.path, fileName));
  // Never overwrite an earlier download of the same report.
  for (var n = 2; await file.exists(); n++) {
    file = File(p.join(dir.path, '$base ($n).pdf'));
  }
  await file.writeAsBytes(bytes, flush: true);
  return 'Saved to ${file.path}';
}
