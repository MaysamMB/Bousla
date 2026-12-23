import 'dart:convert';
import 'dart:typed_data';

import 'package:bousla_app/app_services.dart';
import 'package:bousla_app/data/ai/course_material_keeper.dart';
import 'package:bousla_app/data/ai/material_transcriber.dart';
import 'package:bousla_app/data/ai/question_generator.dart';
import 'package:bousla_app/data/fake/in_memory_content_repository.dart';
import 'package:bousla_app/data/fake/in_memory_session_repository.dart';
import 'package:bousla_app/data/firebase/firestore_material_text_store.dart';
import 'package:bousla_app/data/repositories/material_text_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Transcriber implements MaterialTranscriber {
  _Transcriber({this.fail = false});
  final bool fail;
  var calls = 0;

  @override
  Future<String> transcribe(MaterialFile pdf) async {
    calls++;
    if (fail) {
      throw const QuestionGenerationException(GenerationProblem.dailyQuota);
    }
    return 'Page 1:\nالمفتاح الأساسي';
  }
}

MaterialFile _text(String name, String text) => MaterialFile(
      name: name,
      mimeType: 'text/plain',
      bytes: Uint8List.fromList(utf8.encode(text)),
    );

final _pdf = MaterialFile(
  name: 'syllabus.pdf',
  mimeType: 'application/pdf',
  bytes: Uint8List(8),
);

AppServices _services(
        {MaterialTranscriber? transcriber, MaterialTextStore? store}) =>
    AppServices(
      content: InMemoryContentRepository(),
      sessions: InMemorySessionRepository(),
      materialTranscriber: transcriber,
      materialTexts: store,
    );

void main() {
  test('a text is kept 3 days after upload, then deleted', () async {
    var now = DateTime(2026, 12, 23, 10);
    final store = InMemoryMaterialTextStore(now: () => now);
    await store.save('c', name: 'ch1.pptx', kind: 'pptx', text: 'Slide 1');
    now = DateTime(2026, 12, 25, 10);
    await store.save('c', name: 'ch2.pptx', kind: 'pptx', text: 'Slide 2');
    final first = (await store.list('c')).first;
    expect(first.expiresAt, DateTime(2026, 12, 26, 10));

    now = DateTime(2026, 12, 26, 10, 1);
    expect([for (final m in await store.list('c')) m.name], ['ch2.pptx']);
    now = DateTime(2026, 12, 29);
    await store.deleteExpired(['c']);
    expect(await store.list('c'), isEmpty);
  });

  test('a long text is cut and says so; deleting one keeps the others',
      () async {
    final store = InMemoryMaterialTextStore();
    await store.save('c',
        name: 'big.docx',
        kind: 'docx',
        text: 'x' * (MaterialTextStore.maxChars + 5));
    await store.save('c', name: 'b.txt', kind: 'text', text: 'b');
    final saved = await store.list('c');
    expect(saved.first.text.length, MaterialTextStore.maxChars);
    expect(saved.first.truncated, isTrue);
    await store.delete('c', saved.first.id);
    expect([for (final m in await store.list('c')) m.name], ['b.txt']);
  });

  test('the Firestore document holds the text, not the owner', () {
    final json =
        materialTextToJson(name: 'ch1.pptx', kind: 'pptx', text: 'Slide 1');
    expect(
        json.keys.toSet(), {'name', 'kind', 'text', 'truncated', 'created_at'});
    expect(materialKindOf('Week3.PPTX'), 'pptx');
    expect(materialKindOf('a.pdf'), 'pdf');
    expect(materialKindOf('notes.md'), 'text');
  });

  test('slides are kept as their text, with no AI request', () async {
    final t = _Transcriber();
    final s = _services(transcriber: t);
    expect(
        await keepCourseMaterial(s, 'c', _text('ch2.pptx', 'Slide 1:\nKeys')),
        isTrue);
    final kept = await s.materialTexts.list('c');
    expect(kept.single.text, 'Slide 1:\nKeys');
    expect(kept.single.kind, 'pptx');
    expect(t.calls, 0);
    expect(s.recentMaterials.of('c'), hasLength(1));
  });

  test('a PDF is read by AI first; if AI fails it stays in this tab only',
      () async {
    final ok = _services(transcriber: _Transcriber());
    expect(await keepCourseMaterial(ok, 'c', _pdf), isTrue);
    final kept = (await ok.materialTexts.list('c')).single;
    expect(kept.kind, 'pdf');
    expect(kept.text, contains('المفتاح الأساسي'));

    final failing = _services(transcriber: _Transcriber(fail: true));
    expect(await keepCourseMaterial(failing, 'c', _pdf), isFalse);
    expect(await failing.materialTexts.list('c'), isEmpty);
    expect(failing.recentMaterials.of('c'), hasLength(1));

    final noAi = _services();
    expect(await keepCourseMaterial(noAi, 'c', _pdf), isFalse);
  });
}
