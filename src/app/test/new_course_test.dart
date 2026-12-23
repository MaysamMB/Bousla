import 'dart:typed_data';

import 'package:bousla_app/app.dart';
import 'package:bousla_app/app_services.dart';
import 'package:bousla_app/data/ai/question_generator.dart';
import 'package:bousla_app/data/ai/topic_generator.dart';
import 'package:bousla_app/data/fake/in_memory_content_repository.dart';
import 'package:bousla_app/data/fake/in_memory_session_repository.dart';
import 'package:bousla_app/data/repositories/content_repository.dart';
import 'package:bousla_app/features/instructor/new_course/course_topics.dart';
import 'package:bousla_app/features/instructor/new_course/new_course_screen.dart';
import 'package:bousla_engine/bousla_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTopics implements TopicGenerator {
  _FakeTopics(this.result);

  TopicParseResult result;
  MaterialFile? lastMaterial;
  List<LocalizedText> lastKnown = const [];

  @override
  String get modelName => 'model-x';

  @override
  Future<TopicParseResult> proposeTopics({
    required MaterialFile material,
    required int maxTopics,
    List<LocalizedText> knownTopics = const [],
  }) async {
    lastMaterial = material;
    lastKnown = knownTopics;
    return result;
  }
}

final _syllabus = MaterialFile(
  name: 'networks_syllabus.pdf',
  mimeType: 'application/pdf',
  bytes: Uint8List(10),
);

void main() {
  group('courseTopicsFrom', () {
    test('kept, complete topics with IDs from their English names', () {
      final rows = [
        TopicRow(
            key: 'osi_model',
            ar: 'نموذج OSI',
            en: 'OSI Model',
            proposedByAi: true),
        TopicRow(
            key: 'routing',
            ar: 'التوجيه',
            en: 'IP Routing',
            prerequisites: ['osi_model', 'subnets'],
            proposedByAi: true),
        // Unticked: not saved, and not a prerequisite.
        TopicRow(
            key: 'subnets', ar: 'الشبكات الفرعية', en: 'Subnets', keep: false),
        // Incomplete: not saved.
        TopicRow(key: 'manual_1', ar: 'بدون اسم إنجليزي'),
        // Same English name: a unique ID; no Latin letters: `topic`.
        TopicRow(key: 'manual_2', ar: 'نموذج', en: 'OSI model'),
        TopicRow(key: 'manual_3', ar: 'أمن', en: 'أمن'),
      ];
      final topics = courseTopicsFrom(rows);
      expect([for (final t in topics) t.id],
          ['osi_model', 'ip_routing', 'osi_model_2', 'topic']);
      // Renamed in English: the ID follows the name the instructor kept.
      expect(topics[1].prerequisites, ['osi_model']);
      expect(topics[0].proposedByAi, isTrue);
      expect(topics[2].proposedByAi, isFalse);
    });
  });

  test('a created course is listed and works like any other', () async {
    final repo = InMemoryContentRepository();
    final course = await repo.createCourse(
      name: const LocalizedText(ar: 'الشبكات', en: 'Computer Networks'),
      topics: const [
        NewCourseTopic(
            id: 'routing', name: LocalizedText(ar: 'التوجيه', en: 'Routing')),
      ],
    );
    expect(course.id, startsWith('computer_networks_'));
    expect(
        [for (final c in await repo.listCourses()) c.id], contains(course.id));
    expect((await repo.listConcepts(course.id)).single.id, 'routing');
    // Its questions are its own.
    final saved = await repo.saveAiDrafts(
      course.id,
      materialName: 'w1.pdf',
      modelName: 'm',
      drafts: const [
        GeneratedQuestion(
          conceptIds: ['routing'],
          prompt: LocalizedText(ar: 'ما التوجيه؟', en: 'What is routing?'),
          options: [
            GeneratedOption(id: 'a', text: LocalizedText(ar: 'أ', en: 'A')),
            GeneratedOption(id: 'b', text: LocalizedText(ar: 'ب', en: 'B')),
          ],
          correctOptionId: 'a',
        ),
      ],
    );
    expect(saved, hasLength(1));
    expect(
        await repo.listQuestions(course.id, approvedOnly: false), hasLength(1));
    expect(await repo.listQuestions('database_systems', approvedOnly: false),
        isNot(contains(saved.single)));
  });

  testWidgets('an instructor creates a course from AI-proposed topics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final generator = _FakeTopics(
      const TopicParseResult(
        courseName: LocalizedText(ar: 'الشبكات', en: 'Computer Networks'),
        accepted: [
          GeneratedTopic(
            id: 'osi_model',
            name: LocalizedText(ar: 'نموذج OSI', en: 'OSI Model'),
            sourceLocation: 'pages 2-5',
          ),
          GeneratedTopic(
            id: 'routing',
            name: LocalizedText(ar: 'التوجيه', en: 'Routing'),
            prerequisites: ['osi_model'],
          ),
          GeneratedTopic(
            id: 'history',
            name: LocalizedText(ar: 'تاريخ الإنترنت', en: 'Internet history'),
          ),
        ],
        dropped: [TopicIssue.nameArabicHasNoArabicLetters],
      ),
    );
    final content = InMemoryContentRepository();
    final services = AppServices(
      content: content,
      sessions: InMemorySessionRepository(),
      inMemory: true,
      topicGenerator: generator,
      initialLocale: const Locale('en'),
    );
    await tester.pumpWidget(BouslaApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I'm an instructor"));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('new-course')));
    await tester.pumpAndSettle();
    expect(find.byType(NewCourseScreen), findsOneWidget);
    // Nothing to create yet.
    final create = find.byKey(const ValueKey('create-course'));
    expect(tester.widget<FilledButton>(create).onPressed, isNull);

    // The file picker is replaced: open the screen's own picker through
    // a new screen with a fake one.
    Navigator.of(tester.element(find.byType(NewCourseScreen))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Database Systems'))).push(
      MaterialPageRoute<void>(
        builder: (_) => NewCourseScreen(pickMaterial: () async => _syllabus),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('propose-topics')));
    await tester.pumpAndSettle();
    expect(generator.lastMaterial?.name, 'networks_syllabus.pdf');
    expect(
      find.text('AI proposed 3 topics. Check each one before creating the '
          'course. · 1 dropped by the automatic checks'),
      findsOneWidget,
    );
    // The suggested course name fills the empty fields.
    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Comes after: OSI Model'), findsOneWidget);
    expect(find.text('Proposed by AI · pages 2-5'), findsOneWidget);

    // A second chapter: its file adds only what is new, and AI is told
    // what the course already has.
    generator.result = const TopicParseResult(
      dropped: [],
      accepted: [
        GeneratedTopic(
          id: 'routing',
          name: LocalizedText(ar: 'التوجيه', en: 'routing'),
        ),
        GeneratedTopic(
          id: 'bgp',
          name: LocalizedText(ar: 'بروتوكول BGP', en: 'BGP'),
          prerequisites: ['routing'],
          sourceLocation: 'chapter 2',
        ),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('propose-topics')));
    await tester.pumpAndSettle();
    expect(
      [for (final t in generator.lastKnown) t.en],
      ['OSI Model', 'Routing', 'Internet history'],
    );
    expect(find.text('Comes after: Routing'), findsOneWidget);
    expect(find.textContaining('Already on the list, left out: 1'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('topics-files')), findsOneWidget);

    // The instructor drops a topic, then creates the course.
    await tester.tap(find.byKey(const ValueKey('keep-f1_history')));
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle();

    final courses = await content.listCourses();
    final added = courses.singleWhere((c) => c.name.en == 'Computer Networks');
    expect(services.selectedCourseId.value, added.id);
    // Its files are kept in this tab, to draft questions without
    // choosing them again.
    expect(services.recentMaterials.of(added.id), hasLength(1));
    final concepts = await content.listConcepts(added.id);
    expect([for (final c in concepts) c.id], ['osi_model', 'routing', 'bgp']);
    expect(concepts[1].prerequisites, ['osi_model']);
    expect(concepts[1].status, ReviewStatus.approved);
    // A prerequisite across chapters is kept.
    expect(concepts[2].prerequisites, ['routing']);
    expect(find.byType(NewCourseScreen), findsNothing);
  });

  testWidgets('without AI, topics are written by hand', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = AppServices(
      content: InMemoryContentRepository(),
      sessions: InMemorySessionRepository(),
      inMemory: true,
      initialLocale: const Locale('ar'),
    );
    await tester.pumpWidget(
      ServicesScope(
        services: services,
        child: BouslaApp(services: services),
      ),
    );
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const NewCourseScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('propose-topics')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('add-topic')));
    await tester.pump();
    expect(find.byKey(const ValueKey('topic-ar-manual_1')), findsOneWidget);
    expect(
        find.text(
            'أضف اسم المادة باللغتين وموضوعًا واحدًا محدّدًا على الأقل باسميه.'),
        findsOneWidget);
  });
}
