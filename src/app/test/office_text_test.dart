import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bousla_app/data/ai/office_text.dart';
import 'package:bousla_app/data/ai/question_generator.dart';
import 'package:bousla_app/features/instructor/content_review/generate_from_material.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((name, text) {
    final bytes = utf8.encode(text);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

String _slide(List<List<String>> paragraphs) =>
    '<p:sld xmlns:a="a"><p:cSld><p:spTree>'
    '${[
      for (final p in paragraphs)
        '<a:p>${[
          for (final r in p) '<a:r><a:rPr lang="ar"/><a:t>$r</a:t></a:r>'
        ].join()}</a:p>'
    ].join()}'
    '</p:spTree></p:cSld></p:sld>';

void main() {
  test('a PowerPoint gives its text slide by slide, in order, with notes', () {
    final pptx = _zip({
      // Saved out of order, and slide 10 after slide 2.
      'ppt/slides/slide10.xml': _slide([
        ['Normalization'],
      ]),
      'ppt/slides/slide2.xml': _slide([
        ['المفتاح ', 'الأساسي (Primary Key)'],
        ['Unique &amp; not NULL'],
      ]),
      'ppt/slides/slide1.xml': _slide([
        ['Database Systems'],
      ]),
      'ppt/notesSlides/notesSlide2.xml': _slide([
        ['Give an example'],
        ['2'],
      ]),
      '[Content_Types].xml': '<Types/>',
    });
    expect(
      pptxText(pptx),
      'Slide 1:\nDatabase Systems\n\n'
      'Slide 2:\nالمفتاح الأساسي (Primary Key)\nUnique & not NULL\n'
      'Notes: Give an example\n\n'
      'Slide 10:\nNormalization',
    );
  });

  test('a Word file gives its paragraphs', () {
    final docx = _zip({
      'word/document.xml': '<w:document><w:body>'
          '<w:p><w:r><w:t>Chapter 1</w:t></w:r></w:p>'
          '<w:p><w:r><w:t xml:space="preserve">Keys </w:t></w:r>'
          '<w:r><w:t>&#1575;&#1604;&#1605;&#1601;&#1578;&#1575;&#1581;</w:t></w:r></w:p>'
          '</w:body></w:document>',
    });
    expect(docxText(docx), 'Chapter 1\nKeys المفتاح');
  });

  test('an Office file is sent as text; a broken or old one is refused', () {
    final file = materialFrom(
      'week3.PPTX',
      _zip({
        'ppt/slides/slide1.xml': _slide([
          ['SQL'],
        ]),
      }),
    );
    expect(file.mimeType, 'text/plain');
    expect(file.name, 'week3.PPTX');
    expect(utf8.decode(file.bytes), 'Slide 1:\nSQL');

    expect(materialFrom('a.pdf', Uint8List(3)).mimeType, 'application/pdf');
    expect(
      () => materialFrom('broken.pptx', Uint8List.fromList([1, 2, 3])),
      throwsA(isA<QuestionGenerationException>().having(
          (e) => e.problem, 'problem', GenerationProblem.unsupportedFile)),
    );
    expect(
      () => materialFrom('old.ppt', Uint8List(3)),
      throwsA(isA<QuestionGenerationException>()),
    );
  });
}
