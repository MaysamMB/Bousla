/// Proposing the topics (concepts) of a new course from the instructor's
/// material, so a course can be set up without a seed script.
///
/// This file has no network code. It builds the instructions and the JSON
/// schema sent to the model, and checks what comes back. The result is only
/// a *proposal*: the instructor keeps, renames or drops each topic before the
/// course is created. Topic IDs are made here from the English name, never
/// taken from the model, so they are stable and language-independent.
library;

import 'dart:convert';

import '../models.dart';
import 'model_json.dart';

/// A topic proposed by the model that passed [parseTopicDrafts].
class GeneratedTopic {
  const GeneratedTopic({
    required this.id,
    required this.name,
    this.prerequisites = const [],
    this.sourceLocation,
  });

  /// Made from the English name (`primary_keys`), unique in the proposal.
  final String id;
  final LocalizedText name;

  /// IDs of earlier topics in the same proposal. Only earlier ones are kept,
  /// so the prerequisites can never form a cycle.
  final List<String> prerequisites;

  /// Where in the material the topic is covered, e.g. "pages 3-7".
  final String? sourceLocation;
}

/// Why a proposed topic was dropped before reaching the instructor.
enum TopicIssue {
  /// The whole answer was not the JSON object asked for.
  invalidJson,

  /// A topic entry is not an object or misses its names.
  malformed,
  nameArabicMissing,
  nameEnglishMissing,

  /// The Arabic name has no Arabic letters (e.g. English copied twice).
  nameArabicHasNoArabicLetters,

  /// Same English name as an earlier topic.
  duplicate,
}

class TopicParseResult {
  const TopicParseResult({
    required this.accepted,
    required this.dropped,
    this.courseName,
  });

  final List<GeneratedTopic> accepted;
  final List<TopicIssue> dropped;

  /// The course name the model suggested, when both languages were given.
  /// Only a suggestion for an empty name field.
  final LocalizedText? courseName;
}

const minProposedTopics = 2;
const maxProposedTopics = 15;
const _maxNameLength = 80;
final _arabicLetter = RegExp(r'[؀-ۿ]');

/// Instructions sent with the material, in English (models follow English
/// instructions most reliably); the topic names are asked in both languages.
String buildTopicDraftingInstructions({
  required int maxTopics,
  List<LocalizedText> knownTopics = const [],
}) {
  final known = knownTopics.isEmpty
      ? ''
      : '''

The course already has these topics, from its other chapters or files:
${[for (final t in knownTopics) '- ${t.en} / ${t.ar}'].join('\n')}
This file is another part of the same course. List only topics it adds that are not in that list (also not under another name). If it adds none, return an empty topics list.''';
  return '''
You help a university instructor set up a new course in a learning app. The course material (a syllabus, lecture notes or slides) is attached.

List the main topics a student must understand in this course, at most $maxTopics. Rules:
1. Use only what the material covers. Do not add topics that are not in it.
2. A topic is a concept that can be checked with a few short questions, for example "Primary keys" or "Normalization". Not a chapter title like "Week 3", and not something too small like a single definition.
3. Give every topic a short name in Arabic (name_ar, in Arabic letters, keeping common English technical terms in brackets when that helps) and in English (name_en). No numbering in the names.
4. Put the topics in teaching order. In prerequisites, give the numbers (1 = the first topic in your list) of earlier topics that must be understood before this one. Use an empty list when there is none.
5. source_location says where the material covers the topic, for example "pages 3-7" or "section 2", so the instructor can check it quickly.
6. course_name_ar and course_name_en: the course name as the material gives it, or an empty string if it does not say.
Answer with JSON only, following the schema.$known''';
}

/// The JSON schema of the model's answer.
Map<String, Object?> topicDraftingJsonSchema() => {
      'type': 'object',
      'properties': {
        'course_name_ar': {'type': 'string'},
        'course_name_en': {'type': 'string'},
        'topics': {
          'type': 'array',
          'items': {
            'type': 'object',
            'properties': {
              'name_ar': {'type': 'string'},
              'name_en': {'type': 'string'},
              'prerequisites': {
                'type': 'array',
                'items': {'type': 'integer'},
              },
              'source_location': {'type': 'string'},
            },
            'required': ['name_ar', 'name_en', 'prerequisites'],
          },
        },
      },
      'required': ['topics'],
    };

/// Checks the model's answer. Keeps at most [maxCount] topics.
TopicParseResult parseTopicDrafts(String modelText, {required int maxCount}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(stripCodeFence(modelText));
  } on FormatException {
    return const TopicParseResult(
      accepted: [],
      dropped: [TopicIssue.invalidJson],
    );
  }
  final list = switch (decoded) {
    {'topics': final List<Object?> t} => t,
    final List<Object?> t => t,
    _ => null,
  };
  if (list == null) {
    return const TopicParseResult(
      accepted: [],
      dropped: [TopicIssue.invalidJson],
    );
  }

  String? text(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.length > _maxNameLength ? t.substring(0, _maxNameLength) : t;
  }

  final accepted = <GeneratedTopic>[];
  final dropped = <TopicIssue>[];
  // The model's numbering (1-based position in its list) → our ID.
  final idByNumber = <int, String>{};
  final usedIds = <String>{};
  for (var i = 0; i < list.length; i++) {
    if (accepted.length >= maxCount) break;
    final entry = list[i];
    if (entry is! Map) {
      dropped.add(TopicIssue.malformed);
      continue;
    }
    final ar = text(entry['name_ar']);
    final en = text(entry['name_en']);
    final issue = switch ((ar, en)) {
      (null, _) || (_, null) => TopicIssue.malformed,
      ('', _) => TopicIssue.nameArabicMissing,
      (_, '') => TopicIssue.nameEnglishMissing,
      (final a?, _) when !_arabicLetter.hasMatch(a) =>
        TopicIssue.nameArabicHasNoArabicLetters,
      _ => null,
    };
    if (issue != null) {
      dropped.add(issue);
      continue;
    }
    final base = topicIdFrom(en!);
    if (base.isEmpty || usedIds.contains(base)) {
      dropped.add(TopicIssue.duplicate);
      continue;
    }
    usedIds.add(base);
    final prerequisites = <String>[];
    final raw = entry['prerequisites'];
    if (raw is List) {
      for (final n in raw) {
        final number = n is num ? n.toInt() : null;
        final id = idByNumber[number];
        // Only earlier, kept topics: no cycles, no dangling links.
        if (number != null && number <= i && id != null) {
          if (!prerequisites.contains(id)) prerequisites.add(id);
        }
      }
    }
    final location = text(entry['source_location']);
    accepted.add(
      GeneratedTopic(
        id: base,
        name: LocalizedText(ar: ar!, en: en),
        prerequisites: prerequisites,
        sourceLocation: location == null || location.isEmpty ? null : location,
      ),
    );
    idByNumber[i + 1] = base;
  }

  LocalizedText? courseName;
  if (decoded
      case {
        'course_name_ar': final String cAr,
        'course_name_en': final String cEn,
      } when cAr.trim().isNotEmpty && cEn.trim().isNotEmpty) {
    courseName = LocalizedText(ar: cAr.trim(), en: cEn.trim());
  }
  return TopicParseResult(
    accepted: accepted,
    dropped: dropped,
    courseName: courseName,
  );
}

/// A stable, language-independent ID from an English name:
/// "Primary Keys (PK)" → `primary_keys_pk`. At most 40 characters.
String topicIdFrom(String englishName) {
  final slug = englishName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final cut = slug.length > 40 ? slug.substring(0, 40) : slug;
  return cut.replaceAll(RegExp(r'_+$'), '');
}
