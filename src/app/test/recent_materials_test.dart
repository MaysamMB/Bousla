import 'dart:typed_data';

import 'package:bousla_app/data/ai/question_generator.dart';
import 'package:bousla_app/data/ai/recent_materials.dart';
import 'package:flutter_test/flutter_test.dart';

MaterialFile _f(String name) =>
    MaterialFile(name: name, mimeType: 'text/plain', bytes: Uint8List(1));

void main() {
  test('files are kept per course, newest last, same name replaced', () {
    final r = RecentMaterials()
      ..add('a', _f('ch1.pdf'))
      ..add('a', _f('ch2.pptx'))
      ..add('b', _f('other.pdf'))
      ..add('a', _f('ch1.pdf'));
    expect([for (final f in r.of('a')) f.name], ['ch2.pptx', 'ch1.pdf']);
    expect(r.of('none'), isEmpty);
    r.forget('a');
    expect(r.of('a'), isEmpty);
    expect(r.of('b'), hasLength(1));
  });

  test('only the newest files are kept', () {
    final r = RecentMaterials();
    for (var i = 1; i <= 9; i++) {
      r.add('a', _f('$i.pdf'));
    }
    expect(r.of('a'), hasLength(RecentMaterials.perCourse));
    expect(r.of('a').first.name, '4.pdf');
  });
}
