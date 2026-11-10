import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String?> saveReport(Uint8List bytes, String fileName) async {
  if (Platform.isAndroid || Platform.isIOS) {
    // On phones the picker writes the bytes itself.
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save report',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      bytes: bytes,
    );
    return path == null ? null : 'Report saved ✓';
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
