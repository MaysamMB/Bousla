import 'package:bousla_engine/bousla_engine.dart';

import 'question_generator.dart';

/// Proposes the topics (concepts) of a new course from its material. The
/// result has passed the engine's checks ([parseTopicDrafts]) but is only a
/// proposal: the instructor keeps, renames or drops each topic before the
/// course is created. Errors are [QuestionGenerationException]s, as for
/// question drafting.
abstract interface class TopicGenerator {
  /// Model name, kept with the topics for transparency.
  String get modelName;

  /// [knownTopics]: topics the course already has (from its other
  /// chapters or files); only topics this file adds are proposed.
  Future<TopicParseResult> proposeTopics({
    required MaterialFile material,
    required int maxTopics,
    List<LocalizedText> knownTopics = const [],
  });
}
