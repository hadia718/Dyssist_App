// lib/services/document_text_service.dart
//
// Turns an uploaded file into plain text that can be shown and read aloud.
// Shared by the Text Reader and Text to Speech tools.
//
// The file type is worked out from its contents first and its extension
// second, so a file with a missing or wrong extension still opens:
//
//  * Plain text (txt, md, csv, json, srt, …)      decoded (UTF-8/UTF-16/Latin-1)
//  * HTML / XML                                    tags stripped
//  * RTF                                           control words stripped
//  * PDF                                           text layer; scanned PDFs are
//                                                  rendered and read like photos
//  * Word .docx, PowerPoint .pptx, Excel .xlsx,
//    OpenDocument .odt/.odp/.ods, EPUB books       text pulled from the XML inside
//  * Old Word .doc                                 best-effort text recovery
//  * Photos / images                               read by the Writing Helper API
//                                                  (on-device OCR as a fallback)

import 'dart:convert';
import 'dart:io' show File;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

import 'ocr_service.dart';
import 'writing_helper_api_service.dart';

/// A file couldn't be turned into text. [message] is safe to show a child.
class DocumentReadException implements Exception {
  final String message;
  const DocumentReadException(this.message);

  @override
  String toString() => message;
}

class DocumentTextService {
  DocumentTextService._();

  /// Every extension the pickers offer. Anything else can still be picked
  /// where the platform allows "all files"; it is then sniffed by content.
  static const supportedExtensions = [
    // text
    'txt', 'text', 'md', 'markdown', 'csv', 'tsv', 'log', 'json', 'yaml',
    'yml', 'ini', 'srt', 'vtt', 'xml', 'html', 'htm', 'xhtml', 'rtf',
    // documents
    'pdf', 'docx', 'docm', 'dotx', 'doc', 'odt', 'ott', 'pptx', 'odp',
    'xlsx', 'ods', 'epub',
    // images
    'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'heic', 'heif', 'tif', 'tiff',
  ];

  /// Android's picker rejects extensions it has no MIME type for, so phones
  /// show every file and rely on [extract] working the type out; desktop and
  /// web get the tidier filtered list.
  static bool get _filterPicker =>
      kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS);

  static FileType get pickerType =>
      _filterPicker ? FileType.custom : FileType.any;

  static List<String>? get pickerExtensions =>
      _filterPicker ? supportedExtensions : null;

  static const _imageExtensions = {
    'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'heic', 'heif', 'tif', 'tiff',
  };

  /// Whether [name] looks like a photo, so a caller can show a preview.
  static bool isImage(String name, Uint8List bytes) =>
      _sniff(name, bytes) == _Kind.image;

  /// Extracts readable text from [bytes]. [path] (not on web) lets photos
  /// fall back to on-device OCR when the server can't be reached.
  static Future<String> extract({
    required String name,
    required Uint8List bytes,
    String? path,
  }) async {
    if (bytes.isEmpty) {
      throw const DocumentReadException('That file looks empty — try another one. 📄');
    }

    final kind = _sniff(name, bytes);
    String text;
    switch (kind) {
      case _Kind.image:
        text = await _imageText(name, bytes, path);
      case _Kind.pdf:
        text = await compute(_pdfText, bytes);
        if (_isBlank(text)) text = await _scannedPdfText(bytes);
      case _Kind.unknownBinary:
        throw const DocumentReadException(
            "I can't read that kind of file. Try a PDF, Word, text file or a photo. 📄");
      default:
        text = await compute(_documentText, _Job(kind, bytes));
    }

    text = _tidy(text);
    if (_isBlank(text)) {
      throw DocumentReadException(kind == _Kind.image
          ? 'No text found in that picture. Try a clearer photo. 📷'
          : "I couldn't find any words in that file. 📄");
    }
    return text;
  }

  // ── Working out the file type ──────────────────────────────────────

  static _Kind _sniff(String name, Uint8List b) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';

    bool starts(List<int> sig) {
      if (b.length < sig.length) return false;
      for (var i = 0; i < sig.length; i++) {
        if (b[i] != sig[i]) return false;
      }
      return true;
    }

    if (starts([0x25, 0x50, 0x44, 0x46])) return _Kind.pdf; // %PDF
    if (starts([0x50, 0x4B, 0x03, 0x04])) return _zipKind(b, ext);
    if (starts([0xD0, 0xCF, 0x11, 0xE0])) return _Kind.legacyWord; // OLE (.doc)
    if (starts([0xFF, 0xD8, 0xFF]) || // jpeg
        starts([0x89, 0x50, 0x4E, 0x47]) || // png
        starts([0x47, 0x49, 0x46, 0x38]) || // gif
        starts([0x42, 0x4D]) && _imageExtensions.contains(ext) || // bmp
        (b.length > 12 &&
            String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') ||
        (b.length > 12 &&
            String.fromCharCodes(b.sublist(4, 8)) == 'ftyp' &&
            _imageExtensions.contains(ext)) ||
        starts([0x49, 0x49, 0x2A, 0x00]) ||
        starts([0x4D, 0x4D, 0x00, 0x2A])) {
      return _Kind.image;
    }
    if (_imageExtensions.contains(ext)) return _Kind.image;
    if (ext == 'rtf' || starts(ascii.encode(r'{\rtf'))) return _Kind.rtf;
    if (ext == 'pdf') return _Kind.pdf;
    if (ext == 'doc') return _Kind.legacyWord;

    if (_looksLikeText(b)) {
      if (const {'html', 'htm', 'xhtml', 'xml'}.contains(ext)) {
        return _Kind.html;
      }
      final head = _decodeText(b.sublist(0, b.length.clamp(0, 512)))
          .trimLeft()
          .toLowerCase();
      if (head.startsWith('<!doctype html') || head.startsWith('<html')) {
        return _Kind.html;
      }
      return _Kind.text;
    }
    return _Kind.unknownBinary;
  }

  static _Kind _zipKind(Uint8List b, String ext) {
    try {
      final names =
          ZipDecoder().decodeBytes(b).files.map((f) => f.name).toSet();
      if (names.contains('word/document.xml')) return _Kind.docx;
      if (names.any((n) => n.startsWith('ppt/slides/'))) return _Kind.pptx;
      if (names.contains('xl/sharedStrings.xml') ||
          names.any((n) => n.startsWith('xl/worksheets/'))) {
        return _Kind.xlsx;
      }
      if (names.contains('META-INF/container.xml') && ext == 'epub' ||
          names.any((n) => n.endsWith('.opf'))) {
        return _Kind.epub;
      }
      if (names.contains('content.xml')) return _Kind.openDocument;
    } catch (_) {}
    return _Kind.unknownBinary;
  }

  /// Mostly printable characters (allowing UTF-8/UTF-16 text).
  static bool _looksLikeText(Uint8List b) {
    if (b.length >= 2 &&
        ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
      return true;
    }
    final sample = b.length > 4096 ? b.sublist(0, 4096) : b;
    var bad = 0;
    for (final c in sample) {
      if (c == 0) return false;
      if (c < 0x09 || (c > 0x0D && c < 0x20)) bad++;
    }
    return bad <= sample.length * 0.02;
  }

  // ── Images ─────────────────────────────────────────────────────────

  static Future<String> _imageText(
      String name, Uint8List bytes, String? path) async {
    try {
      final result = await WritingHelperApiService.check(
        imageBytes: bytes,
        // The backend checks the extension, so always send one it accepts.
        imageFilename: _imageExtensions.contains(
                name.contains('.') ? name.split('.').last.toLowerCase() : '')
            ? name
            : 'photo.jpg',
        mode: 'strict',
      );
      final corrected = result.correctedText.trim();
      return corrected.isNotEmpty ? corrected : result.rawText.trim();
    } catch (e) {
      debugPrint('[DocumentText] writing helper failed: $e');
      if (kIsWeb || path == null) {
        throw DocumentReadException(e is WritingHelperApiException
            ? e.friendlyMessage
            : "Couldn't read that picture. Please try again. 📷");
      }
      try {
        return await OcrService.instance.extractTextFromImage(File(path));
      } catch (e) {
        debugPrint('[DocumentText] on-device OCR failed: $e');
        throw const DocumentReadException(
            "Couldn't read that picture. Please try again. 📷");
      }
    }
  }

  /// A PDF with no text layer is a scan: render the first pages and read
  /// them like photos.
  static Future<String> _scannedPdfText(Uint8List bytes) async {
    const maxPages = 5;
    final out = StringBuffer();
    try {
      var page = 0;
      await for (final raster in Printing.raster(
        bytes,
        pages: List.generate(maxPages, (i) => i),
        dpi: 150,
      )) {
        page++;
        final png = await raster.toPng();
        final text = await _imageText('page$page.png', png, null);
        if (text.trim().isNotEmpty) out.writeln(text.trim());
      }
    } on DocumentReadException {
      rethrow;
    } catch (e) {
      debugPrint('[DocumentText] could not render scanned PDF: $e');
    }
    return out.toString();
  }

  // ── Cleanup helpers ───────────────────────────────────────────────

  static bool _isBlank(String s) => s.trim().isEmpty;

  /// Normalises line endings, trims trailing spaces and collapses runs of
  /// blank lines so the reader isn't full of gaps.
  static String _tidy(String s) => s
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\u00A0', ' ')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

enum _Kind {
  text, html, rtf, pdf, docx, pptx, xlsx, openDocument, epub, legacyWord,
  image, unknownBinary,
}

class _Job {
  final _Kind kind;
  final Uint8List bytes;
  const _Job(this.kind, this.bytes);
}

// ── Extractors (run in a background isolate via compute) ─────────────

String _pdfText(Uint8List bytes) {
  final doc = PdfDocument(inputBytes: bytes);
  try {
    final extractor = PdfTextExtractor(doc);
    final pages = <String>[];
    for (var i = 0; i < doc.pages.count; i++) {
      // Line-by-line extraction is more reliable than extractText(), which
      // drops words in PDFs that position each word separately.
      final lines = extractor.extractTextLines(startPageIndex: i, endPageIndex: i);
      pages.add(lines.isNotEmpty
          ? lines.map((l) => l.text).join('\n')
          : extractor.extractText(startPageIndex: i, endPageIndex: i));
    }
    return pages.join('\n\n');
  } finally {
    doc.dispose();
  }
}

String _documentText(_Job job) {
  final b = job.bytes;
  switch (job.kind) {
    case _Kind.text:
      return _decodeText(b);
    case _Kind.html:
      return _htmlToText(_decodeText(b));
    case _Kind.rtf:
      return _rtfToText(latin1.decode(b, allowInvalid: true));
    case _Kind.docx:
      return _docxText(ZipDecoder().decodeBytes(b));
    case _Kind.pptx:
      return _pptxText(ZipDecoder().decodeBytes(b));
    case _Kind.xlsx:
      return _xlsxText(ZipDecoder().decodeBytes(b));
    case _Kind.openDocument:
      return _openDocumentText(ZipDecoder().decodeBytes(b));
    case _Kind.epub:
      return _epubText(ZipDecoder().decodeBytes(b));
    case _Kind.legacyWord:
      return _legacyWordText(b);
    default:
      return '';
  }
}

String _decodeText(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) {
    return utf8.decode(b.sublist(3), allowMalformed: true);
  }
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return _utf16(b.sublist(2), littleEndian: true);
  }
  if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) {
    return _utf16(b.sublist(2), littleEndian: false);
  }
  final text = utf8.decode(b, allowMalformed: true);
  // Lots of replacement characters means it wasn't UTF-8 (e.g. Windows-1252).
  final broken = '\uFFFD'.allMatches(text).length;
  return broken > text.length * 0.01 ? latin1.decode(b) : text;
}

String _utf16(Uint8List b, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < b.length; i += 2) {
    units.add(littleEndian ? b[i] | (b[i + 1] << 8) : (b[i] << 8) | b[i + 1]);
  }
  return String.fromCharCodes(units);
}

String? _zipString(Archive zip, String name) {
  final file = zip.findFile(name);
  if (file == null) return null;
  return utf8.decode(file.content as List<int>, allowMalformed: true);
}

/// Text of one element, honouring the tab/break/space markers each format
/// uses, and skipping alternate copies (mc:Fallback) Word keeps of shapes.
String _xmlRunText(XmlElement e) {
  final out = StringBuffer();
  void walk(XmlNode n) {
    if (n is XmlText) {
      out.write(n.value);
      return;
    }
    if (n is! XmlElement) return;
    switch (n.name.qualified) {
      case 'mc:Fallback':
        return;
      case 'w:tab':
      case 'text:tab':
        out.write('\t');
        return;
      case 'w:br':
      case 'w:cr':
      case 'a:br':
      case 'text:line-break':
        out.write('\n');
        return;
      case 'text:s':
        out.write(' ' * (int.tryParse(n.getAttribute('text:c') ?? '') ?? 1));
        return;
      case 'w:instrText': // field codes, not visible text
      case 'w:delText': // deleted (tracked-change) text
        return;
    }
    for (final c in n.children) {
      walk(c);
    }
  }

  walk(e);
  return out.toString();
}

Iterable<XmlElement> _paragraphs(XmlDocument doc, String tag) =>
    doc.descendants.whereType<XmlElement>().where((e) =>
        e.name.qualified == tag &&
        !e.ancestors.whereType<XmlElement>().any((a) =>
            a.name.qualified == tag || a.name.qualified == 'mc:Fallback'));

String _docxText(Archive zip) {
  final xml = _zipString(zip, 'word/document.xml');
  if (xml == null) return '';
  final doc = XmlDocument.parse(xml);
  return _paragraphs(doc, 'w:p').map(_xmlRunText).join('\n');
}

String _pptxText(Archive zip) {
  final slide = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
  final slides = zip.files.where((f) => slide.hasMatch(f.name)).toList()
    ..sort((a, b) => int.parse(slide.firstMatch(a.name)!.group(1)!)
        .compareTo(int.parse(slide.firstMatch(b.name)!.group(1)!)));
  return slides.map((f) {
    final doc = XmlDocument.parse(
        utf8.decode(f.content as List<int>, allowMalformed: true));
    return _paragraphs(doc, 'a:p').map(_xmlRunText).join('\n');
  }).join('\n\n');
}

String _xlsxText(Archive zip) {
  final xml = _zipString(zip, 'xl/sharedStrings.xml');
  if (xml == null) return '';
  final doc = XmlDocument.parse(xml);
  return doc.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'si')
      .map((e) => e.descendants
          .whereType<XmlElement>()
          .where((t) => t.name.local == 't')
          .map((t) => t.innerText)
          .join())
      .where((s) => s.trim().isNotEmpty)
      .join('\n');
}

String _openDocumentText(Archive zip) {
  final xml = _zipString(zip, 'content.xml');
  if (xml == null) return '';
  final doc = XmlDocument.parse(xml);
  return doc.descendants
      .whereType<XmlElement>()
      .where((e) =>
          (e.name.qualified == 'text:p' || e.name.qualified == 'text:h') &&
          !e.ancestors.whereType<XmlElement>().any((a) =>
              a.name.qualified == 'text:p' || a.name.qualified == 'text:h'))
      .map(_xmlRunText)
      .join('\n');
}

String _epubText(Archive zip) {
  final container = _zipString(zip, 'META-INF/container.xml');
  String? opfPath;
  if (container != null) {
    opfPath = XmlDocument.parse(container)
        .descendants
        .whereType<XmlElement>()
        .firstWhere((e) => e.name.local == 'rootfile',
            orElse: () => XmlElement(XmlName('none')))
        .getAttribute('full-path');
  }
  opfPath ??= zip.files
      .map((f) => f.name)
      .firstWhere((n) => n.endsWith('.opf'), orElse: () => '');
  if (opfPath.isEmpty) return '';

  final opfXml = _zipString(zip, opfPath);
  if (opfXml == null) return '';
  final opf = XmlDocument.parse(opfXml);
  final base =
      opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';

  final manifest = <String, String>{};
  for (final item in opf.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'item')) {
    final id = item.getAttribute('id');
    final href = item.getAttribute('href');
    if (id != null && href != null) manifest[id] = Uri.decodeFull(href);
  }

  final chapters = opf.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'itemref')
      .map((e) => manifest[e.getAttribute('idref')])
      .whereType<String>();

  return chapters
      .map((href) => _zipString(zip, '$base$href'))
      .whereType<String>()
      .map(_htmlToText)
      .join('\n\n');
}

String _htmlToText(String html) {
  var s = html
      .replaceAll(
          RegExp(r'<(script|style|head)[^>]*>.*?</\1>',
              caseSensitive: false, dotAll: true),
          '')
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(
          RegExp(r'<\s*(br|/p|/div|/li|/h[1-6]|/tr|/blockquote|/section)\b[^>]*>',
              caseSensitive: false),
          '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  s = s.replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (m) {
    final code = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
    return code == null ? '' : String.fromCharCode(code);
  });
  const entities = {
    '&nbsp;': ' ', '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"',
    '&apos;': "'", '&rsquo;': '’', '&lsquo;': '‘', '&rdquo;': '”',
    '&ldquo;': '“', '&mdash;': '—', '&ndash;': '–', '&hellip;': '…',
  };
  entities.forEach((k, v) => s = s.replaceAll(k, v));
  return s
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
      .join('\n');
}

String _rtfToText(String rtf) {
  final out = StringBuffer();
  var depth = 0;
  // Groups whose contents aren't body text (fonts, colours, metadata…).
  final skipAt = <int>[];
  const skipGroups = {
    'fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'header', 'footer',
    'listtable', 'listoverridetable', 'generator', 'themedata', 'datastore',
  };
  var i = 0;
  while (i < rtf.length) {
    final c = rtf[i];
    if (c == '{') {
      depth++;
      i++;
      continue;
    }
    if (c == '}') {
      if (skipAt.isNotEmpty && skipAt.last == depth) skipAt.removeLast();
      depth--;
      i++;
      continue;
    }
    final skipping = skipAt.isNotEmpty;
    if (c == '\\') {
      if (i + 1 >= rtf.length) break;
      final next = rtf[i + 1];
      if (next == '*') {
        skipAt.add(depth);
        i += 2;
        continue;
      }
      if (next == "'" && i + 3 < rtf.length) {
        final code = int.tryParse(rtf.substring(i + 2, i + 4), radix: 16);
        if (!skipping && code != null) out.write(String.fromCharCode(code));
        i += 4;
        continue;
      }
      if (!RegExp(r'[a-zA-Z]').hasMatch(next)) {
        if (!skipping && '\\{}'.contains(next)) out.write(next);
        i += 2;
        continue;
      }
      final m = RegExp(r'\\([a-zA-Z]+)(-?\d+)? ?').matchAsPrefix(rtf, i)!;
      final word = m[1]!;
      if (skipGroups.contains(word)) {
        skipAt.add(depth);
      } else if (!skipping) {
        if (word == 'par' || word == 'line' || word == 'page') out.write('\n');
        if (word == 'tab') out.write('\t');
        if (word == 'u' && m[2] != null) {
          var code = int.parse(m[2]!);
          if (code < 0) code += 65536;
          out.write(String.fromCharCode(code));
          // Skip the ANSI stand-in character that follows \uN.
          final after = m.end;
          if (after < rtf.length && rtf[after] != '\\' && rtf[after] != '{') {
            i = after + 1;
            continue;
          }
        }
      }
      i = m.end;
      continue;
    }
    if (!skipping && c != '\r' && c != '\n') out.write(c);
    i++;
  }
  return out.toString();
}

/// Old binary .doc files store the body as runs of plain characters; pull
/// out the longer readable runs. Good enough to read a simple document aloud.
String _legacyWordText(Uint8List b) {
  final runs = <String>[];
  // UTF-16LE runs
  final utf16 = StringBuffer();
  for (var i = 0; i + 1 < b.length; i += 2) {
    final code = b[i] | (b[i + 1] << 8);
    final printable = code == 0x0D ||
        code == 0x09 ||
        (code >= 0x20 && code < 0xD800 && code != 0xFFFF);
    if (printable && b[i + 1] < 0x30) {
      utf16.writeCharCode(code == 0x0D ? 0x0A : code);
    } else {
      if (utf16.length >= 40) runs.add(utf16.toString());
      utf16.clear();
    }
  }
  if (utf16.length >= 40) runs.add(utf16.toString());
  if (runs.isNotEmpty) return runs.join('\n');

  // 8-bit runs
  final ansi = StringBuffer();
  for (final c in b) {
    if (c == 0x0D || c == 0x09 || (c >= 0x20 && c < 0x7F)) {
      ansi.writeCharCode(c == 0x0D ? 0x0A : c);
    } else {
      if (ansi.length >= 40) runs.add(ansi.toString());
      ansi.clear();
    }
  }
  if (ansi.length >= 40) runs.add(ansi.toString());
  return runs.join('\n');
}
