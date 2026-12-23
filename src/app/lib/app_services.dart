import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';

import 'data/fake/in_memory_content_repository.dart';
import 'data/fake/in_memory_follow_up_repository.dart';
import 'data/ai/feedback_explainer.dart';
import 'data/ai/practice_quiz_generator.dart';
import 'data/ai/topic_generator.dart';
import 'data/ai/question_generator.dart';
import 'data/ai/material_transcriber.dart';
import 'data/ai/recent_materials.dart';
import 'data/repositories/material_text_repository.dart';
import 'data/ai/resource_suggester.dart';
import 'data/ai/teaching_draft_generator.dart';
import 'data/fake/in_memory_session_repository.dart';
import 'data/repositories/auth_service.dart';
import 'data/repositories/content_repository.dart';
import 'data/repositories/follow_up_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/session_repository.dart';
import 'data/repositories/ai_report_repository.dart';
import 'shared/theme_mode_store.dart';

/// Everything screens need from outside the UI. In-memory for
/// development, or Firebase when configured (see main.dart).
class AppServices {
  AppServices({
    required this.content,
    required this.sessions,
    AuthService? auth,
    this.inMemory = false,
    this.questionGenerator,
    this.topicGenerator,
    this.feedbackExplainer,
    this.teachingDraftGenerator,
    this.resourceSuggester,
    this.practiceQuizGenerator,
    this.materialTranscriber,
    MaterialTextStore? materialTexts,
    ProfileRepository? profiles,
    FollowUpRepository? followUps,
    AiReportRepository? aiReports,
    Locale initialLocale = const Locale('ar'),
  })  : auth = auth ?? InMemoryAuthService(),
        profiles = profiles ?? InMemoryProfileRepository(),
        aiReports = aiReports ?? InMemoryAiReportRepository(),
        materialTexts = materialTexts ?? InMemoryMaterialTextStore(),
        locale = ValueNotifier(initialLocale) {
    this.followUps = followUps ??
        switch ((content, sessions)) {
          (
            final InMemoryContentRepository c,
            final InMemorySessionRepository s,
          ) =>
            InMemoryFollowUpRepository(
              content: c,
              sessions: s,
              currentUser: this.auth.ensureParticipant,
            ),
          _ => null,
        };
  }

  factory AppServices.inMemory({Locale initialLocale = const Locale('ar')}) =>
      AppServices(
        content: InMemoryContentRepository(),
        sessions: InMemorySessionRepository(),
        inMemory: true,
        initialLocale: initialLocale,
      );

  final ContentRepository content;
  final SessionRepository sessions;

  /// Instructor sign-in and anonymous student participation.
  final AuthService auth;

  /// The optional personal learning profile of a student who linked an
  /// account (architecture §10).
  final ProfileRepository profiles;

  /// The student's private "test my understanding again" follow-ups. Null
  /// when not available: the feedback page then hides the button.
  late final FollowUpRepository? followUps;

  /// True in the offline demo mode (built without Firebase settings): data
  /// lives in this browser tab only and is lost on reload. The app shows a
  /// corner banner so nobody mistakes it for the real deployment.
  final bool inMemory;

  /// Course files used in this tab, to use again without choosing them.
  final recentMaterials = RecentMaterials();

  /// The text of course files, kept 3 days after upload (owner only).
  final MaterialTextStore materialTexts;

  /// Reads a PDF into text so it can be kept. Null without AI.
  final MaterialTranscriber? materialTranscriber;

  /// Reports sent from the "send feedback" button when an AI feature fails.
  final AiReportRepository aiReports;

  /// AI level 1 (drafting questions from material). Null when not
  /// available, e.g. in the offline demo mode: the screen then hides it.
  final QuestionGenerator? questionGenerator;

  /// Proposes a new course's topics from its material. Null without AI.
  final TopicGenerator? topicGenerator;

  /// AI level 2 (explanations in published feedback). Null when not
  /// available: feedback is then published with template explanations.
  final FeedbackExplainer? feedbackExplainer;

  /// "Test my understanding again" with AI: practice questions written for
  /// one student. Null when not available (e.g. offline demo): the
  /// follow-up then uses the questions reserved at publish time.
  final PracticeQuizGenerator? practiceQuizGenerator;

  /// Optional instructor draft generator; absent in offline mode.
  final TeachingDraftGenerator? teachingDraftGenerator;

  /// AI level 1, resources: describes resources to add (never links). Null
  /// when not available; the resources screen then hides the button.
  final ResourceSuggester? resourceSuggester;

  /// Current UI language. Changing it rebuilds the app in that language and
  /// direction (RTL for Arabic, LTR for English).
  final ValueNotifier<Locale> locale;

  /// The course the instructor chose (see `CoursePicker`), shared by the
  /// session and review screens. Null means the first course.
  final ValueNotifier<String?> selectedCourseId = ValueNotifier(null);

  /// Light or dark, chosen with the switch next to the language button and
  /// remembered in this browser. Light by default (as the team asked);
  /// dark only once chosen.
  final ValueNotifier<ThemeMode> themeMode = ValueNotifier(
    loadThemeModeName() == 'dark' ? ThemeMode.dark : ThemeMode.light,
  );

  void toggleThemeMode() {
    themeMode.value =
        themeMode.value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    saveThemeModeName(themeMode.value.name);
  }

  void toggleLanguage() => locale.value = locale.value.languageCode == 'ar'
      ? const Locale('en')
      : const Locale('ar');
}

/// Gives widgets access to [AppServices] with `ServicesScope.of(context)`.
class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ServicesScope>();
    assert(scope != null, 'No ServicesScope above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(ServicesScope oldWidget) =>
      services != oldWidget.services;
}
