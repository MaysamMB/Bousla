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
    this.existing = false,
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

  /// A topic the course already has (editing a course): its ID stays.
  final bool existing;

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

String _sameName(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Rows for the topics AI proposed from one more chapter (or file) of the
/// course. Keys start with [prefix], so they never clash with the rows
/// already there. A proposal with the same Arabic or English name as a
/// row already there is left out, and prerequisites that pointed to it
/// point to that row. Returns the new rows and how many were left out.
(List<TopicRow>, int) chapterRows(
  List<GeneratedTopic> proposed,
  List<TopicRow> current,
  String prefix,
) {
  final byName = <String, String>{};
  for (final r in current) {
    if (!r.keep) continue;
    if (r.en.trim().isNotEmpty) byName['en:${_sameName(r.en)}'] = r.key;
    if (r.ar.trim().isNotEmpty) byName['ar:${_sameName(r.ar)}'] = r.key;
  }
  final keyOf = <String, String>{};
  final fresh = <GeneratedTopic>[];
  for (final t in proposed) {
    final same = byName['en:${_sameName(t.name.en)}'] ??
        byName['ar:${_sameName(t.name.ar)}'];
    if (same != null) {
      keyOf[t.id] = same;
    } else {
      keyOf[t.id] = '$prefix${t.id}';
      fresh.add(t);
    }
  }
  final rows = [
    for (final t in fresh)
      TopicRow(
        key: keyOf[t.id]!,
        ar: t.name.ar,
        en: t.name.en,
        prerequisites: [
          for (final p in t.prerequisites)
            if (keyOf[p] case final k?) k,
        ],
        proposedByAi: true,
        sourceLocation: t.sourceLocation,
      ),
  ];
  return (rows, proposed.length - fresh.length);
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

/// What saving an edited course changes.
class CourseChanges {
  const CourseChanges({
    this.edited = const [],
    this.added = const [],
    this.removed = const [],
  });

  final List<Concept> edited;
  final List<NewCourseTopic> added;
  final List<String> removed;
}

/// Compares the course's [original] topics with the rows on the edit
/// screen. Existing topics keep their IDs (questions point to them), so a
/// rename changes only the names. Unticked existing topics are removed
/// (the screen lets only unused ones be unticked) and dropped from other
/// topics' prerequisites. New rows get IDs from their English names,
/// unique among all the course's topics.
CourseChanges courseChangesFrom(List<Concept> original, List<TopicRow> rows) {
  final removed = [
    for (final r in rows)
      if (r.existing && !r.keep) r.key,
  ];
  final byId = {for (final c in original) c.id: c};
  final edited = <Concept>[];
  for (final r in rows) {
    final old = byId[r.key];
    if (!r.existing || !r.keep || old == null) continue;
    final name =
        r.complete ? LocalizedText(ar: r.ar.trim(), en: r.en.trim()) : old.name;
    final prerequisites = [
      for (final p in old.prerequisites)
        if (!removed.contains(p)) p,
    ];
    if (name.ar != old.name.ar ||
        name.en != old.name.en ||
        prerequisites.length != old.prerequisites.length) {
      edited.add(Concept(
        id: old.id,
        name: name,
        prerequisites: prerequisites,
        status: old.status,
      ));
    }
  }
  final used = {for (final c in original) c.id};
  final kept = {
    for (final r in rows)
      if (r.existing && r.keep) r.key,
  };
  final fresh = [
    for (final r in rows)
      if (!r.existing && r.keep && r.complete) r,
  ];
  final idOf = <String, String>{};
  for (final r in fresh) {
    var id = topicIdFrom(r.en);
    if (id.isEmpty) id = 'topic';
    var unique = id;
    for (var n = 2; used.contains(unique); n++) {
      unique = '${id}_$n';
    }
    used.add(unique);
    idOf[r.key] = unique;
  }
  final added = [
    for (final r in fresh)
      NewCourseTopic(
        id: idOf[r.key]!,
        name: LocalizedText(ar: r.ar.trim(), en: r.en.trim()),
        prerequisites: [
          for (final p in r.prerequisites)
            if (idOf[p] case final id?) id else if (kept.contains(p)) p,
        ],
        proposedByAi: r.proposedByAi,
        sourceLocation: r.sourceLocation,
      ),
  ];
  return CourseChanges(edited: edited, added: added, removed: removed);
}
