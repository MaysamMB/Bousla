import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The AI reads PDF and text, not Office files. A PowerPoint (.pptx) or
/// Word (.docx) file is a zip of XML, so its text is taken out here, on the
/// instructor's device, and sent as text: slide by slide ("Slide 3: …"),
/// with the speaker notes, so the AI can say where a topic is. Pictures and
/// charts are not read. Old binary files (.ppt, .doc) are not supported.

/// The text of a .pptx, slide by slide, or null if it is not one.
String? pptxText(Uint8List bytes) {
  final zip = _unzip(bytes);
  if (zip == null) return null;
  final slides = _numbered(zip, RegExp(r'^ppt/slides/slide(\d+)\.xml$'));
  if (slides.isEmpty) return null;
  final notes = {
    for (final (n, f) in _numbered(
      zip,
      RegExp(r'^ppt/notesSlides/notesSlide(\d+)\.xml$'),
    ))
      n: f,
  };
  final out = StringBuffer();
  for (final (n, file) in slides) {
    final text = _paragraphs(_xml(file), 'a');
    out.writeln('Slide $n:');
    if (text.isNotEmpty) out.writeln(text);
    // Notes files are numbered like their slides in files PowerPoint saves.
    final note = notes[n];
    if (note != null) {
      final t = _paragraphs(_xml(note), 'a')
          .split('\n')
          .where((l) => l.trim().isNotEmpty && !RegExp(r'^\d+$').hasMatch(l))
          .join('\n');
      if (t.isNotEmpty) out.writeln('Notes: $t');
    }
    out.writeln();
  }
  return out.toString().trim();
}

/// The text of a .docx, paragraph by paragraph, or null if it is not one.
String? docxText(Uint8List bytes) {
  final zip = _unzip(bytes);
  final body = zip?.findFile('word/document.xml');
  if (body == null) return null;
  return _paragraphs(_xml(body), 'w');
}

Archive? _unzip(Uint8List bytes) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return null;
  }
}

List<(int, ArchiveFile)> _numbered(Archive zip, RegExp name) {
  final found = <(int, ArchiveFile)>[];
  for (final f in zip.files) {
    final m = name.firstMatch(f.name);
    if (m != null && f.isFile) found.add((int.parse(m.group(1)!), f));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found;
}

String _xml(ArchiveFile f) =>
    utf8.decode(f.readBytes() ?? const [], allowMalformed: true);

/// Text runs (`<a:t>` in PowerPoint, `<w:t>` in Word) joined into their
/// paragraphs (`<a:p>`, `<w:p>`), one paragraph per line.
String _paragraphs(String xml, String ns) {
  final paragraph = RegExp('<$ns:p[ >].*?</$ns:p>', dotAll: true);
  final run = RegExp('<$ns:t(?: [^>]*)?>(.*?)</$ns:t>', dotAll: true);
  final lines = <String>[];
  for (final p in paragraph.allMatches(xml)) {
    final text = [
      for (final r in run.allMatches(p.group(0)!)) _unescape(r.group(1)!),
    ].join().trim();
    if (text.isNotEmpty) lines.add(text);
  }
  return lines.join('\n');
}

String _unescape(String s) => s
    .replaceAllMapped(
      RegExp(r'&#(x?)([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(
        int.parse(m.group(2)!, radix: m.group(1)!.isEmpty ? 10 : 16),
      ),
    )
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
