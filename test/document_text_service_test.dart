import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:dyssist/services/document_text_service.dart';

Uint8List zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((n, c) {
    final data = utf8.encode(c);
    a.addFile(ArchiveFile(n, data.length, data));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

Future<String> read(String name, Uint8List bytes) =>
    DocumentTextService.extract(name: name, bytes: bytes);

void main() {
  test('plain text utf8', () async {
    expect(await read('a.txt', Uint8List.fromList(utf8.encode('My name is Maria.\r\nHello'))),
        'My name is Maria.\nHello');
  });
  test('utf16 text with BOM', () async {
    final units = 'Café time'.codeUnits;
    final b = <int>[0xFF, 0xFE];
    for (final u in units) { b..add(u & 0xFF)..add(u >> 8); }
    expect(await read('a.txt', Uint8List.fromList(b)), 'Café time');
  });
  test('no extension still sniffed as text', () async {
    expect(await read('README', Uint8List.fromList(utf8.encode('Just words'))), 'Just words');
  });
  test('html', () async {
    expect(await read('a.html', Uint8List.fromList(utf8.encode(
        '<html><head><title>x</title><style>p{}</style></head><body><h1>Title</h1><p>Tom &amp; Jerry<br>run</p><script>bad()</script></body></html>'))),
        'Title\nTom & Jerry\nrun');
  });
  test('rtf', () async {
    final rtf = r"{\rtf1\ansi{\fonttbl{\f0 Arial;}}{\colortbl;\red0\green0\blue0;}\f0 Hello \b world\b0\par Caf\'e9 time\par}";
    expect(await read('a.rtf', Uint8List.fromList(latin1.encode(rtf))), 'Hello world\nCafé time');
  });
  test('docx', () async {
    final b = zip({
      '[Content_Types].xml': '<Types/>',
      'word/document.xml': '<w:document xmlns:w="w"><w:body>'
          '<w:p><w:r><w:t>First</w:t></w:r><w:r><w:t xml:space="preserve"> line</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>Second</w:t><w:tab/><w:t>tabbed</w:t></w:r></w:p>'
          '</w:body></w:document>',
    });
    expect(await read('a.docx', b), 'First line\nSecond\ttabbed');
  });
  test('pptx slide order', () async {
    final b = zip({
      'ppt/slides/slide10.xml': '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:r><a:t>Ten</a:t></a:r></a:p></p:sld>',
      'ppt/slides/slide2.xml': '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:r><a:t>Two</a:t></a:r></a:p></p:sld>',
    });
    expect(await read('a.pptx', b), 'Two\n\nTen');
  });
  test('odt', () async {
    final b = zip({
      'mimetype': 'application/vnd.oasis.opendocument.text',
      'content.xml': '<office:document-content xmlns:office="o" xmlns:text="t"><office:body><office:text>'
          '<text:h>Heading</text:h><text:p>Some<text:s/>text <text:span>here</text:span></text:p>'
          '</office:text></office:body></office:document-content>',
    });
    expect(await read('a.odt', b), 'Heading\nSome text here');
  });
  test('xlsx shared strings', () async {
    final b = zip({
      'xl/worksheets/sheet1.xml': '<worksheet/>',
      'xl/sharedStrings.xml': '<sst xmlns="s"><si><t>Apple</t></si><si><r><t>Ban</t></r><r><t>ana</t></r></si></sst>',
    });
    expect(await read('a.xlsx', b), 'Apple\nBanana');
  });
  test('epub spine order', () async {
    final b = zip({
      'mimetype': 'application/epub+zip',
      'META-INF/container.xml': '<container><rootfiles><rootfile full-path="OEBPS/book.opf"/></rootfiles></container>',
      'OEBPS/book.opf': '<package><manifest><item id="c1" href="ch1.xhtml"/><item id="c2" href="ch2.xhtml"/></manifest>'
          '<spine><itemref idref="c2"/><itemref idref="c1"/></spine></package>',
      'OEBPS/ch1.xhtml': '<html><body><p>Chapter one</p></body></html>',
      'OEBPS/ch2.xhtml': '<html><body><p>Chapter two</p></body></html>',
    });
    expect(await read('book.epub', b), 'Chapter two\n\nChapter one');
  });
  test('pdf text layer', () async {
    final doc = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('My name is Maria Lewis')))
      ..addPage(pw.Page(build: (_) => pw.Text('Page two words')));
    final out = await read('a.pdf', await doc.save());
    expect(out, contains('My name is Maria Lewis'));
    expect(out, contains('Page two words'));
  });
  test('binary junk is rejected kindly', () async {
    expect(() => read('a.bin', Uint8List.fromList(List.generate(500, (i) => i % 7))),
        throwsA(isA<DocumentReadException>()));
  });
}
