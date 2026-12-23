import 'package:bousla_app/app.dart';
import 'package:bousla_app/app_services.dart';
import 'package:bousla_app/data/fake/in_memory_content_repository.dart';
import 'package:bousla_app/data/fake/in_memory_session_repository.dart';
import 'package:bousla_app/data/repositories/auth_service.dart';
import 'package:bousla_app/data/repositories/content_repository.dart';
import 'package:bousla_app/features/instructor/new_course/course_topics.dart';
import 'package:bousla_app/features/instructor/new_course/edit_course_screen.dart';
import 'package:bousla_engine/bousla_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _db = 'database_systems';

void main() {
  test('courseChangesFrom: renames keep IDs, removals leave prerequisites', () {
    const original = [
      Concept(id: 'a', name: LocalizedText(ar: 'أ', en: 'A')),
      Concept(
        id: 'b',
        name: LocalizedText(ar: 'ب', en: 'B'),
        prerequisites: ['a'],
      ),
      Concept(id: 'c', name: LocalizedText(ar: 'ج', en: 'C')),
    ];
    final rows = [
      // Removed.
      TopicRow(key: 'a', ar: 'أ', en: 'A', existing: true, keep: false),
      // Its prerequisite was removed: edited.
      TopicRow(key: 'b', ar: 'ب', en: 'B', existing: true),
      // Renamed in English: the ID stays.
      TopicRow(key: 'c', ar: 'ج', en: 'Cee', existing: true),
      // New, its English name already an ID: made unique.
      TopicRow(key: 'manual_1', ar: 'جديد', en: 'C'),
      // Incomplete: not added.
      TopicRow(key: 'manual_2', ar: 'ناقص'),
    ];
    final changes = courseChangesFrom(original, rows);
    expect(changes.removed, ['a']);
    expect([for (final c in changes.edited) c.id], ['b', 'c']);
    expect(changes.edited.first.prerequisites, isEmpty);
    expect(changes.edited.last.name.en, 'Cee');
    expect([for (final t in changes.added) t.id], ['c_2']);
  });

  test('in memory: a course is renamed, its topics changed, then deleted',
      () async {
    final repo = InMemoryContentRepository();
    await repo.updateCourse(
      _db,
      name: const LocalizedText(ar: 'قواعد البيانات', en: 'Databases'),
      edited: const [
        Concept(
          id: 'primary_key',
          name: LocalizedText(ar: 'المفتاح', en: 'Keys'),
          prerequisites: ['relational_model'],
        ),
      ],
      added: const [
        NewCourseTopic(
          id: 'sql',
          name: LocalizedText(ar: 'لغة SQL', en: 'SQL'),
        ),
      ],
    );
    expect((await repo.listCourses()).single.name.en, 'Databases');
    final concepts = await repo.listConcepts(_db);
    expect(concepts.firstWhere((c) => c.id == 'primary_key').name.en, 'Keys');
    expect(concepts.last.id, 'sql');
    // Questions still point to the same topic.
    expect(
      (await repo.listQuestions(_db)).any(
        (q) => q.conceptIds.contains('primary_key'),
      ),
      isTrue,
    );
    await repo.updateCourse(
      _db,
      name: const LocalizedText(ar: 'قواعد البيانات', en: 'Databases'),
      removed: const ['sql'],
    );
    expect([for (final c in await repo.listConcepts(_db)) c.id],
        isNot(contains('sql')));

    final added = await repo.createCourse(
      name: const LocalizedText(ar: 'الشبكات', en: 'Networks'),
      topics: const [
        NewCourseTopic(id: 'osi', name: LocalizedText(ar: 'OSI', en: 'OSI')),
      ],
    );
    await repo.deleteCourse(added.id);
    await repo.deleteCourse(_db);
    expect(await repo.listCourses(), isEmpty);
    expect(await repo.listQuestions(_db, approvedOnly: false), isEmpty);
  });

  Future<AppServices> openEdit(
    WidgetTester tester, {
    Future<void> Function(AppServices)? before,
  }) async {
    tester.view.physicalSize = const Size(1000, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = AppServices(
      content: InMemoryContentRepository(),
      sessions: InMemorySessionRepository(),
      inMemory: true,
      initialLocale: const Locale('en'),
    );
    await before?.call(services);
    await tester.pumpWidget(BouslaApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I'm an instructor"));
    await tester.pumpAndSettle();
    return services;
  }

  testWidgets('an instructor renames a course and adds a topic', (
    tester,
  ) async {
    final services = await openEdit(tester);
    await tester.tap(find.byKey(const ValueKey('edit-course')));
    await tester.pumpAndSettle();
    expect(find.byType(EditCourseScreen), findsOneWidget);
    // Every sample topic has questions: none can be removed.
    expect(find.text('Used by questions (2), so it stays.'), findsWidgets);
    final keep = tester.widget<Checkbox>(
      find.byKey(const ValueKey('edit-keep-primary_key')),
    );
    expect(keep.onChanged, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('edit-course-name-en')),
      'Databases 1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('edit-topic-en-primary_key')),
      'Primary Keys',
    );
    await tester.tap(find.byKey(const ValueKey('edit-add-topic')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('edit-topic-ar-manual_1')),
      'لغة SQL',
    );
    await tester.enterText(
      find.byKey(const ValueKey('edit-topic-en-manual_1')),
      'SQL',
    );
    // Unfocus before settling (a blinking cursor never settles).
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('save-course')));
    await tester.tap(find.byKey(const ValueKey('save-course')));
    await tester.pumpAndSettle();

    expect(find.byType(EditCourseScreen), findsNothing);
    expect(find.text('Databases 1'), findsWidgets);
    final concepts = await services.content.listConcepts(_db);
    expect(
      concepts.firstWhere((c) => c.id == 'primary_key').name.en,
      'Primary Keys',
    );
    expect(concepts.last.id, 'sql');
  });

  testWidgets('a course with sessions cannot be deleted', (
    tester,
  ) async {
    final services = await openEdit(tester);
    await services.sessions.createSession(
      courseId: _db,
      ownerId: InMemoryAuthService.devInstructorId,
      questions: const [],
    );
    await tester.tap(find.byKey(const ValueKey('edit-course')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('delete-course')));
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('delete-course')))
          .onPressed,
      isNull,
    );
    expect(find.textContaining('This course has sessions (1)'), findsOneWidget);
  });

  testWidgets('a new course without sessions is deleted with its content', (
    tester,
  ) async {
    final other = await openEdit(
      tester,
      before: (services) async {
        final added = await services.content.createCourse(
          name: const LocalizedText(ar: 'الشبكات', en: 'Networks'),
          topics: const [
            NewCourseTopic(
              id: 'osi',
              name: LocalizedText(ar: 'OSI', en: 'OSI'),
            ),
          ],
        );
        services.selectedCourseId.value = added.id;
      },
    );
    await tester.tap(find.byKey(const ValueKey('edit-course')));
    await tester.pumpAndSettle();
    expect(find.text('Networks'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('delete-course')));
    await tester.tap(find.byKey(const ValueKey('delete-course')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-course')));
    await tester.pumpAndSettle();

    expect(find.byType(EditCourseScreen), findsNothing);
    expect(
      [for (final c in await other.content.listCourses()) c.id],
      [_db],
    );
    expect(other.selectedCourseId.value, isNull);
  });
}
