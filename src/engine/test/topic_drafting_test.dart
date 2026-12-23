import 'dart:convert';

import 'package:bousla_engine/bousla_engine.dart';
import 'package:test/test.dart';

String _answer(List<Object?> topics, {String ar = '', String en = ''}) =>
    jsonEncode({'course_name_ar': ar, 'course_name_en': en, 'topics': topics});

Map<String, Object?> _t(String ar, String en, [List<int> pre = const []]) =>
    {'name_ar': ar, 'name_en': en, 'prerequisites': pre};

void main() {
  test('keeps bilingual topics with IDs made from the English name', () {
    final r = parseTopicDrafts(
      _answer([
        _t('الكيانات والعلاقات', 'Entities and Relationships'),
        {
          ..._t('المفتاح الأساسي (Primary Key)', 'Primary Keys (PK)', [1]),
          'source_location': 'pages 3-7',
        },
      ], ar: 'قواعد البيانات', en: 'Database Systems'),
      maxCount: 10,
    );
    expect(r.dropped, isEmpty);
    expect([for (final t in r.accepted) t.id],
        ['entities_and_relationships', 'primary_keys_pk']);
    expect(r.accepted[1].prerequisites, ['entities_and_relationships']);
    expect(r.accepted[1].sourceLocation, 'pages 3-7');
    expect(r.courseName?.en, 'Database Systems');
  });

  test('prerequisites point only to earlier kept topics (no cycles)', () {
    final r = parseTopicDrafts(
      _answer([
        _t('أ', 'A', [2]), // later topic: dropped link
        _t('ب', 'B', [1, 1, 3, 99]), // self, later and unknown: dropped
        _t('ج', 'C', [1, 2]),
      ]),
      maxCount: 10,
    );
    expect(r.accepted[0].prerequisites, isEmpty);
    expect(r.accepted[1].prerequisites, ['a']);
    expect(r.accepted[2].prerequisites, ['a', 'b']);
  });

  test('drops topics without Arabic letters, missing names or duplicates', () {
    final r = parseTopicDrafts(
      _answer([
        _t('Normalization', 'Normalization'),
        _t('', 'Joins'),
        _t('الربط', ''),
        _t('التطبيع', 'Normalization'),
        _t('التطبيع مجددًا', 'normalization!'),
        'not an object',
      ]),
      maxCount: 10,
    );
    expect([for (final t in r.accepted) t.id], ['normalization']);
    expect(r.dropped, [
      TopicIssue.nameArabicHasNoArabicLetters,
      TopicIssue.nameArabicMissing,
      TopicIssue.nameEnglishMissing,
      TopicIssue.duplicate,
      TopicIssue.malformed,
    ]);
    // An empty course name is no suggestion.
    expect(r.courseName, isNull);
  });

  test('a link to a dropped topic is not kept', () {
    final r = parseTopicDrafts(
      _answer([
        _t('', 'Dropped'),
        _t('ب', 'B', [1])
      ]),
      maxCount: 10,
    );
    expect(r.accepted.single.prerequisites, isEmpty);
  });

  test('invalid JSON, code fences and the limit', () {
    expect(parseTopicDrafts('no json', maxCount: 5).dropped,
        [TopicIssue.invalidJson]);
    final fenced = '```json\n${_answer([_t('أ', 'A'), _t('ب', 'B')])}\n```';
    expect(parseTopicDrafts(fenced, maxCount: 1).accepted.length, 1);
  });

  test('topic IDs are stable slugs', () {
    expect(topicIdFrom('  SQL: SELECT & JOIN  '), 'sql_select_join');
    expect(topicIdFrom('مفاهيم'), '');
    expect(topicIdFrom('a' * 60).length, 40);
  });

  test('the instructions ask for both languages and a limit', () {
    final s = buildTopicDraftingInstructions(maxTopics: 8);
    expect(s, contains('at most 8'));
    expect(s, contains('name_ar'));
    expect(topicDraftingJsonSchema()['required'], ['topics']);
  });

  test('instructions for another chapter list the topics the course has', () {
    expect(
      buildTopicDraftingInstructions(maxTopics: 8),
      isNot(contains('already has')),
    );
    final s = buildTopicDraftingInstructions(
      maxTopics: 8,
      knownTopics: const [
        LocalizedText(ar: 'المفتاح الأساسي', en: 'Primary keys'),
      ],
    );
    expect(s, contains('already has these topics'));
    expect(s, contains('- Primary keys / المفتاح الأساسي'));
    expect(s, contains('only topics it adds'));
  });
}
