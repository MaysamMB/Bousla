import 'dart:async';

import 'package:bousla_engine/bousla_engine.dart' show Concept, LocalizedText;
import 'package:flutter/material.dart';

import '../../../app_services.dart';
import '../../../data/ai/question_generator.dart';
import '../../../data/models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/language.dart';
import '../../../shared/widgets/language_switcher.dart';
import '../content_review/generate_from_material.dart';
import 'course_topics.dart';
import 'new_course_screen.dart';
import '../../../shared/widgets/ai_report_button.dart';
import '../../../data/ai/course_material_keeper.dart';

/// What happened on the edit screen (popped to the session screen).
enum CourseEditResult { saved, deleted }

/// An instructor renames a course and its topics, adds topics, removes
/// topics no question uses, or deletes a course that has no sessions.
/// Topic IDs never change, so every question stays linked to its topic.
class EditCourseScreen extends StatefulWidget {
  const EditCourseScreen({
    super.key,
    required this.course,
    this.pickMaterial = pickMaterialFile,
  });

  final Course course;
  final PickMaterial pickMaterial;

  @override
  State<EditCourseScreen> createState() => _EditCourseScreenState();
}

class _Loaded {
  const _Loaded({
    required this.concepts,
    required this.questionsPerTopic,
    required this.questionCount,
    required this.sessionCount,
  });

  final List<Concept> concepts;
  final Map<String, int> questionsPerTopic;
  final int questionCount;
  final int sessionCount;
}

class _EditCourseScreenState extends State<EditCourseScreen> {
  late final _nameAr = TextEditingController(text: widget.course.name.ar);
  late final _nameEn = TextEditingController(text: widget.course.name.en);
  final _rows = <TopicRow>[];
  var _nextManual = 1;
  _Loaded? _loaded;
  Object? _loadError;
  bool _busy = false;
  bool _proposing = false;
  GenerationProblem? _problem;
  final _files = <String>[];

  /// After a proposal: topics added from the file, and repeats left out.
  (int, int)? _chapter;

  @override
  void initState() {
    super.initState();
    // After the first frame: the services come from the widget tree.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final services = ServicesScope.of(context);
    final id = widget.course.id;
    try {
      final concepts = await services.content.listConcepts(id);
      final questions =
          await services.content.listQuestions(id, approvedOnly: false);
      final owner = services.auth.instructorId;
      final sessions = owner == null
          ? const []
          : await services.sessions.listSessions(ownerId: owner, courseId: id);
      final perTopic = <String, int>{};
      for (final q in questions) {
        for (final c in q.conceptIds) {
          perTopic[c] = (perTopic[c] ?? 0) + 1;
        }
      }
      if (!mounted) return;
      setState(() {
        _loaded = _Loaded(
          concepts: concepts,
          questionsPerTopic: perTopic,
          questionCount: questions.length,
          sessionCount: sessions.length,
        );
        _rows
          ..clear()
          ..addAll([
            for (final c in concepts)
              TopicRow(
                key: c.id,
                ar: c.name.ar,
                en: c.name.en,
                prerequisites: c.prerequisites,
                existing: true,
              ),
          ]);
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  bool get _canSave =>
      !_busy &&
      _loaded != null &&
      _nameAr.text.trim().isNotEmpty &&
      _nameEn.text.trim().isNotEmpty &&
      _rows.any((r) => r.keep && r.complete);

  Future<void> _save() async {
    final loaded = _loaded;
    if (loaded == null) return;
    final l = AppLocalizations.of(context);
    final services = ServicesScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final changes = courseChangesFrom(loaded.concepts, _rows);
    setState(() => _busy = true);
    try {
      await services.content.updateCourse(
        widget.course.id,
        name: LocalizedText(ar: _nameAr.text.trim(), en: _nameEn.text.trim()),
        edited: changes.edited,
        added: changes.added,
        removed: changes.removed,
      );
      messenger.showSnackBar(SnackBar(content: Text(l.instructorCourseSaved)));
      navigator.pop(CourseEditResult.saved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(l.instructorCourseSaveFailed)),
      );
    }
  }

  Future<void> _delete() async {
    final loaded = _loaded;
    if (loaded == null || loaded.sessionCount > 0) return;
    final l = AppLocalizations.of(context);
    final services = ServicesScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final name = widget.course.name.of(currentLanguage(context));
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.instructorCourseDeleteTitle),
        content: Text(
          '$name\n\n${l.instructorCourseDeleteBody(loaded.questionCount)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-course'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.instructorCourseDeleteConfirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await services.content.deleteCourse(widget.course.id);
      services.recentMaterials.forget(widget.course.id);
      if (services.selectedCourseId.value == widget.course.id) {
        services.selectedCourseId.value = null;
      }
      messenger.showSnackBar(
        SnackBar(content: Text(l.instructorCourseDeleted)),
      );
      navigator.pop(CourseEditResult.deleted);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(l.instructorCourseSaveFailed)),
      );
    }
  }

  /// Topics from one more chapter (or file): AI proposes only what is not
  /// in the course yet; each one is a new topic the instructor checks.
  Future<void> _proposeFromChapter() async {
    final generator = ServicesScope.of(context).topicGenerator;
    if (generator == null) return;
    setState(() => _problem = null);
    try {
      final file = await widget.pickMaterial();
      if (file == null || !mounted) return;
      setState(() => _proposing = true);
      final result = await generator.proposeTopics(
        material: file,
        maxTopics: NewCourseScreen.maxTopics,
        knownTopics: [
          for (final r in _rows)
            if (r.keep && r.complete)
              LocalizedText(ar: r.ar.trim(), en: r.en.trim()),
        ],
      );
      if (!mounted) return;
      setState(() {
        _proposing = false;
        final (rows, repeated) =
            chapterRows(result.accepted, _rows, 'f${_files.length + 1}_');
        _files.add(file.name);
        unawaited(keepCourseMaterial(
          ServicesScope.of(context),
          widget.course.id,
          file,
        ));
        _chapter = (rows.length, repeated);
        _rows.addAll(rows);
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final loaded = _loaded;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.instructorEditCourse),
        actions: const [LanguageSwitcher()],
      ),
      body: loaded == null
          ? Center(
              child: _loadError == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l.instructorCourseSaveFailed,
                        textAlign: TextAlign.center,
                      ),
                    ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    TextField(
                      key: const ValueKey('edit-course-name-ar'),
                      controller: _nameAr,
                      maxLength: 120,
                      textDirection: TextDirection.rtl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l.instructorCourseNameAr,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const ValueKey('edit-course-name-en'),
                      controller: _nameEn,
                      maxLength: 120,
                      textDirection: TextDirection.ltr,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l.instructorCourseNameEn,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l.instructorTopicsTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l.instructorCourseEditHint,
                      style: theme.textTheme.bodySmall,
                    ),
                    for (final row in _rows)
                      _EditTopicCard(
                        key: ValueKey('edit-topic-${row.key}'),
                        row: row,
                        questions: loaded.questionsPerTopic[row.key] ?? 0,
                        onChanged: () => setState(() {}),
                        onRemove: row.existing
                            ? null
                            : () => setState(() => _rows.remove(row)),
                      ),
                    if (ServicesScope.of(context).topicGenerator != null) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        key: const ValueKey('edit-propose-chapter'),
                        onPressed:
                            _proposing || _busy ? null : _proposeFromChapter,
                        icon: _proposing
                            ? const SizedBox.square(
                                dimension: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome),
                        label: Text(l.instructorTopicsProposeMore),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.instructorTopicsChapterNote,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (_problem case final problem?) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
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
                      if (_chapter case (final added, final repeated))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            [
                              l.instructorTopicsChapterAdded(added),
                              if (repeated > 0)
                                l.instructorTopicsRepeated(repeated),
                              l.instructorTopicsFilesRead(_files.join('، ')),
                            ].join(' · '),
                            key: const ValueKey('edit-chapter-result'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const ValueKey('edit-add-topic'),
                        onPressed: _addTopic,
                        icon: const Icon(Icons.add),
                        label: Text(l.instructorTopicAdd),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const ValueKey('save-course'),
                      onPressed: _canSave ? _save : null,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(l.instructorCourseSave),
                    ),
                    const SizedBox(height: 40),
                    _DeleteSection(
                      sessions: loaded.sessionCount,
                      onDelete: _busy ? null : _delete,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// One topic: its two names; existing topics can be unticked (removed)
/// only when no question uses them.
class _EditTopicCard extends StatefulWidget {
  const _EditTopicCard({
    super.key,
    required this.row,
    required this.questions,
    required this.onChanged,
    this.onRemove,
  });

  final TopicRow row;
  final int questions;
  final VoidCallback onChanged;

  /// Only for topics added on this screen (not saved yet).
  final VoidCallback? onRemove;

  @override
  State<_EditTopicCard> createState() => _EditTopicCardState();
}

class _EditTopicCardState extends State<_EditTopicCard> {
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
    final inUse = widget.questions > 0;
    final remove = widget.onRemove;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (row.existing)
              Checkbox(
                key: ValueKey('edit-keep-${row.key}'),
                value: row.keep,
                semanticLabel: l.instructorTopicKeep,
                // A topic that questions use stays.
                onChanged: inUse
                    ? null
                    : (v) {
                        row.keep = v ?? false;
                        widget.onChanged();
                      },
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: row.keep ? 1 : 0.5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    TextField(
                      key: ValueKey('edit-topic-ar-${row.key}'),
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
                      key: ValueKey('edit-topic-en-${row.key}'),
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
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        !row.existing
                            ? [
                                l.instructorTopicNew,
                                if (row.proposedByAi) l.instructorTopicFromAi,
                                if (row.sourceLocation case final at?) at,
                              ].join(' · ')
                            : inUse
                                ? l.instructorTopicInUse(widget.questions)
                                : row.keep
                                    ? l.instructorTopicUnused
                                    : l.instructorTopicWillRemove,
                        key: ValueKey('edit-topic-note-${row.key}'),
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

class _DeleteSection extends StatelessWidget {
  const _DeleteSection({required this.sessions, required this.onDelete});

  final int sessions;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    final blocked = sessions > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: error.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.instructorCourseDeleteTitle,
            style: theme.textTheme.titleMedium?.copyWith(color: error),
          ),
          const SizedBox(height: 6),
          Text(
            blocked
                ? l.instructorCourseDeleteBlocked(sessions)
                : l.instructorCourseDeleteHint,
            key: const ValueKey('delete-course-note'),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('delete-course'),
            style: OutlinedButton.styleFrom(
              foregroundColor: error,
              side: BorderSide(color: error),
            ),
            onPressed: blocked ? null : onDelete,
            icon: const Icon(Icons.delete_outline),
            label: Text(l.instructorCourseDeleteTitle),
          ),
        ],
      ),
    );
  }
}
