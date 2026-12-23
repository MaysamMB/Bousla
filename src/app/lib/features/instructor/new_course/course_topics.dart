import 'package:bousla_engine/bousla_engine.dart';

import '../../../data/repositories/content_repository.dart';

/// One topic row on the new-course screen.
class TopicRow {
  TopicRow({
    required this.key,
    this.ar = '',
    this.en = '',
    this.prerequisites = const [],
    this.proposedByAi = false,
    this.sourceLocation,
    this.keep = true,
  });

  /// The row's own ID: the AI proposal's ID, or `manual_n`. Prerequisites
  /// point to these.
  final String key;
  String ar;
  String en;
  final List<String> prerequisites;
  final bool proposedByAi;
  final String? sourceLocation;
  bool keep;

  bool get complete => ar.trim().isNotEmpty && en.trim().isNotEmpty;

  factory TopicRow.fromProposal(GeneratedTopic t) => TopicRow(
        key: t.id,
        ar: t.name.ar,
        en: t.name.en,
        prerequisites: t.prerequisites,
        proposedByAi: true,
        sourceLocation: t.sourceLocation,
      );
}

/// The topics to save: kept and complete rows, with IDs made from their
/// English names as the instructor left them (unique; `topic_n` when the
/// name has no Latin letters), and prerequisites only among kept topics.
List<NewCourseTopic> courseTopicsFrom(List<TopicRow> rows) {
  final kept = [
    for (final r in rows)
      if (r.keep && r.complete) r,
  ];
  final idOf = <String, String>{};
  final used = <String>{};
  for (final r in kept) {
    var id = topicIdFrom(r.en);
    if (id.isEmpty) id = 'topic';
    var unique = id;
    for (var n = 2; used.contains(unique); n++) {
      unique = '${id}_$n';
    }
    used.add(unique);
    idOf[r.key] = unique;
  }
  return [
    for (final r in kept)
      NewCourseTopic(
        id: idOf[r.key]!,
        name: LocalizedText(ar: r.ar.trim(), en: r.en.trim()),
        prerequisites: [
          for (final p in r.prerequisites)
            if (idOf[p] case final id?) id,
        ],
        proposedByAi: r.proposedByAi,
        sourceLocation: r.sourceLocation,
      ),
  ];
}
