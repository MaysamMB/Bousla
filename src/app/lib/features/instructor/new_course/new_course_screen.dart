import 'dart:async';

import 'package:bousla_engine/bousla_engine.dart' show LocalizedText;
import 'package:flutter/material.dart';

import '../../../app_services.dart';
import '../../../data/ai/question_generator.dart';
import '../../../data/models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/language_switcher.dart';
import '../content_review/generate_from_material.dart';
import 'course_topics.dart';
import '../../../shared/widgets/ai_report_button.dart';
import '../../../data/ai/course_material_keeper.dart';

/// An instructor adds a course: its name, and its topics. AI may propose
/// the topics from the course material (syllabus, notes, slides); the
/// instructor keeps, renames or removes each one, or writes their own.
/// Nothing is saved before "Create course". Pops with the new [Course].
class NewCourseScreen extends StatefulWidget {
  const NewCourseScreen({super.key, this.pickMaterial = pickMaterialFile});

  final PickMaterial pickMaterial;

  /// The most topics AI may propose for one course.
  static const maxTopics = 12;

  @override
  State<NewCourseScreen> createState() => _NewCourseScreenState();
}

class _NewCourseScreenState extends State<NewCourseScreen> {
  final _nameAr = TextEditingController();
  final _nameEn = TextEditingController();
  final _rows = <TopicRow>[];
  var _nextManual = 1;

  bool _proposing = false;
  bool _creating = false;
  GenerationProblem? _problem;
  String? _modelName;

  /// Shown after an AI proposal: how many were proposed and dropped.
  (int, int)? _proposal;

  /// The files topics were proposed from: a course is often several
  /// chapters, each its own file. Each adds its new topics.
  final _files = <String>[];

  /// The files themselves, remembered for this course once it is created
  /// (see [RecentMaterials]), so drafting questions can use them again.
  final _materials = <MaterialFile>[];

  /// Proposals that repeated a topic already on the list.
  var _repeated = 0;

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    super.dispose();
  }

  bool get _canCreate =>
      !_creating &&
      _nameAr.text.trim().isNotEmpty &&
      _nameEn.text.trim().isNotEmpty &&
      _rows.any((r) => r.keep && r.complete);

  Future<void> _propose() async {
    final generator = ServicesScope.of(context).topicGenerator;
    if (generator == null) return;
    setState(() => _problem = null);
    try {
      final file = await widget.pickMaterial();
      if (file == null || !mounted) return;
      setState(() => _proposing = true);
      final known = [
        for (final r in _rows)
          if (r.keep && r.complete)
            LocalizedText(ar: r.ar.trim(), en: r.en.trim()),
      ];
      final result = await generator.proposeTopics(
        material: file,
        maxTopics: NewCourseScreen.maxTopics,
        knownTopics: known,
      );
      if (!mounted) return;
      setState(() {
        _proposing = false;
        _modelName = generator.modelName;
        // Each file adds the topics it brings; nothing is replaced, so a
        // course can be built chapter by chapter.
        final (rows, repeated) =
            chapterRows(result.accepted, _rows, 'f${_files.length + 1}_');
        _files.add(file.name);
        _materials.add(file);
        _repeated = repeated;
        _proposal = (rows.length, result.dropped.length);
        _rows.addAll(rows);
        if (result.courseName case final name?) {
          if (_nameAr.text.trim().isEmpty) _nameAr.text = name.ar;
          if (_nameEn.text.trim().isEmpty) _nameEn.text = name.en;
        }
        if (result.accepted.isEmpty && known.isEmpty) {
          _problem = GenerationProblem.emptyAnswer;
        }
      });
    } on QuestionGenerationException catch (e) {
      if (mounted) {
        setState(() {
          _proposing = false;
          _problem = e.problem;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _proposing = false;
          _problem = GenerationProblem.unknown;
        });
      }
    }
  }

  void _addTopic() => setState(
        () => _rows.add(TopicRow(key: 'manual_${_nextManual++}')),
      );

  Future<void> _create() async {
    final l = AppLocalizations.of(context);
    final services = ServicesScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _creating = true);
    try {
      final course = await services.content.createCourse(
        name: LocalizedText(ar: _nameAr.text.trim(), en: _nameEn.text.trim()),
        topics: courseTopicsFrom(_rows),
        modelName: _modelName,
      );
      // Kept as text for 3 days (PDFs are read by AI first), in the
      // background: the course is ready now.
      for (final m in _materials) {
        unawaited(keepCourseMaterial(services, course.id, m));
      }
      services.selectedCourseId.value = course.id;
      if (mounted) Navigator.of(context).pop(course);
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      messenger.showSnackBar(SnackBar(content: Text(l.errorGeneric)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final aiAvailable = ServicesScope.of(context).topicGenerator != null;
    final proposal = _proposal;
    final problem = _problem;
    final byKey = {for (final r in _rows) r.key: r};
    return Scaffold(
      appBar: AppBar(
        title: Text(l.instructorNewCourse),
        actions: const [LanguageSwitcher()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              TextField(
                key: const ValueKey('course-name-ar'),
                controller: _nameAr,
                textDirection: TextDirection.rtl,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l.instructorCourseNameAr,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('course-name-en'),
                controller: _nameEn,
                textDirection: TextDirection.ltr,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l.instructorCourseNameEn,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Text(l.instructorTopicsTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(l.instructorTopicsHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 12),
              if (aiAvailable) ...[
                FilledButton.tonalIcon(
                  key: const ValueKey('propose-topics'),
                  onPressed: _proposing || _creating ? null : _propose,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(_files.isEmpty
                      ? l.instructorTopicsPropose
                      : l.instructorTopicsProposeMore),
                ),
                const SizedBox(height: 4),
                Text(l.instructorTopicsFileNote,
                    style: theme.textTheme.bodySmall),
                if (_files.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      l.instructorTopicsFilesRead(_files.join('، ')),
                      key: const ValueKey('topics-files'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
              if (_proposing)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(l.instructorTopicsWorking),
                    ],
                  ),
                ),
              if (problem != null) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    generationProblemText(l, problem),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                AiReportButton(
                  feature: 'course_topics',
                  problem: problem.name,
                  role: 'instructor',
                ),
              ],
              if (proposal != null && (proposal.$1 > 0 || _repeated > 0))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    [
                      l.instructorTopicsProposed(proposal.$1),
                      if (_repeated > 0) l.instructorTopicsRepeated(_repeated),
                      if (proposal.$2 > 0)
                        l.instructorTopicsDropped(proposal.$2),
                    ].join(' · '),
                    key: const ValueKey('topics-proposed'),
                  ),
                ),
              const SizedBox(height: 8),
              for (final r in _rows)
                _TopicCard(
                  key: ValueKey('topic-${r.key}'),
                  row: r,
                  after: [
                    for (final p in r.prerequisites)
                      if (byKey[p] case final pr? when pr.keep) pr,
                  ],
                  onChanged: () => setState(() {}),
                  onRemove: r.proposedByAi
                      ? null
                      : () => setState(() => _rows.remove(r)),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('add-topic'),
                  onPressed: _creating ? null : _addTopic,
                  icon: const Icon(Icons.add),
                  label: Text(l.instructorTopicAdd),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_canCreate && !_creating)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l.instructorCourseCreateNeeds,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              FilledButton.icon(
                key: const ValueKey('create-course'),
                onPressed: _canCreate ? _create : null,
                icon: _creating
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(l.instructorCourseCreate),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One topic: keep or not, its two names, and what it comes after.
class _TopicCard extends StatefulWidget {
  const _TopicCard({
    super.key,
    required this.row,
    required this.after,
    required this.onChanged,
    this.onRemove,
  });

  final TopicRow row;
  final List<TopicRow> after;
  final VoidCallback onChanged;

  /// Only for topics the instructor added; AI topics are unticked instead.
  final VoidCallback? onRemove;

  @override
  State<_TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<_TopicCard> {
  late final _ar = TextEditingController(text: widget.row.ar);
  late final _en = TextEditingController(text: widget.row.en);

  @override
  void dispose() {
    _ar.dispose();
    _en.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final row = widget.row;
    final remove = widget.onRemove;
    final location = row.sourceLocation;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              key: ValueKey('keep-${row.key}'),
              value: row.keep,
              semanticLabel: l.instructorTopicKeep,
              onChanged: (v) {
                row.keep = v ?? false;
                widget.onChanged();
              },
            ),
            Expanded(
              child: Opacity(
                opacity: row.keep ? 1 : 0.5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (row.proposedByAi)
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Row(
                          children: [
                            Icon(Icons.auto_awesome,
                                size: 14, color: theme.colorScheme.primary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                [
                                  l.instructorTopicFromAi,
                                  if (location != null) location,
                                ].join(' · '),
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox(height: 8),
                    TextField(
                      key: ValueKey('topic-ar-${row.key}'),
                      controller: _ar,
                      enabled: row.keep,
                      textDirection: TextDirection.rtl,
                      onChanged: (v) {
                        row.ar = v;
                        widget.onChanged();
                      },
                      decoration: InputDecoration(
                        labelText: l.instructorTopicNameAr,
                        isDense: true,
                      ),
                    ),
                    TextField(
                      key: ValueKey('topic-en-${row.key}'),
                      controller: _en,
                      enabled: row.keep,
                      textDirection: TextDirection.ltr,
                      onChanged: (v) {
                        row.en = v;
                        widget.onChanged();
                      },
                      decoration: InputDecoration(
                        labelText: l.instructorTopicNameEn,
                        isDense: true,
                      ),
                    ),
                    if (widget.after.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          l.instructorTopicAfter(
                            [
                              for (final p in widget.after)
                                Localizations.localeOf(context).languageCode ==
                                        'ar'
                                    ? p.ar
                                    : p.en,
                            ].join('، '),
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (remove != null)
              IconButton(
                tooltip: l.instructorTopicRemove,
                onPressed: remove,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      ),
    );
  }
}
