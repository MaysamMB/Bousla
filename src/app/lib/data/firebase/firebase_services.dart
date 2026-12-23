import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../../app_services.dart';
import 'firebase_auth_service.dart';
import 'firebase_config.dart';
import 'firestore_content_repository.dart';
import 'firestore_follow_up_repository.dart';
import 'firestore_ai_report_repository.dart';
import 'firestore_material_text_store.dart';
import 'gemini_material_transcriber.dart';
import 'firestore_profile_repository.dart';
import 'firestore_session_repository.dart';
import 'gemini_feedback_explainer.dart';
import 'gemini_practice_quiz_generator.dart';
import 'gemini_question_generator.dart';
import 'gemini_resource_suggester.dart';
import 'gemini_teaching_draft_generator.dart';
import 'gemini_topic_generator.dart';

/// Connects to Firebase and returns services backed by Firestore.
/// The longest the whole Firebase startup may take before the app shows a
/// message instead of loading forever.
const startupTimeout = Duration(seconds: 25);

/// The longest App Check may take to start. It protects the Gemini quota but
/// must never keep the app from opening: past this, the app opens without it
/// (AI requests are then refused, the rest works).
const appCheckTimeout = Duration(seconds: 8);

Future<AppServices> firebaseServices(
  FirebaseConfig config, {
  void Function(String stage)? onStage,
}) async {
  onStage?.call('firebase-init');
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: config.apiKey,
      appId: config.appId,
      messagingSenderId: config.messagingSenderId,
      projectId: config.projectId,
      authDomain: config.authDomain.isEmpty ? null : config.authDomain,
    ),
  );
  // App Check proves requests come from our web app, so nobody can use the
  // project's Gemini quota with the (public) web settings. Not used with the
  // emulators. Enforcement is switched on in the Firebase console.
  final appCheck = appCheckWebProvider(config, debugBuild: kDebugMode);
  if (appCheck != null) {
    onStage?.call('app-check');
    try {
      await () async {
        await FirebaseAppCheck.instance.activate(providerWeb: appCheck);
        // Tokens are short-lived: keep them refreshed in the background, so
        // a long lecture does not end with refused AI requests.
        await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
      }()
          .timeout(appCheckTimeout);
    } catch (e) {
      debugPrint('Bousla: App Check did not start ($e); opening without it.');
    }
  }
  onStage?.call('services');
  final auth = FirebaseAuth.instance;
  final db = FirebaseFirestore.instance;
  if (config.useEmulator) {
    await auth.useAuthEmulator(config.emulatorHost, 9099);
    db.useFirestoreEmulator(config.emulatorHost, 8080);
  }
  final authService = FirebaseAuthService(auth, db);
  return AppServices(
    auth: authService,
    content: FirestoreContentRepository(
      db,
      currentUserId: () => auth.currentUser?.uid,
    ),
    sessions: FirestoreSessionRepository(
      db,
      ensureParticipant: authService.ensureParticipant,
    ),
    questionGenerator: GeminiQuestionGenerator(),
    topicGenerator: GeminiTopicGenerator(),
    feedbackExplainer: GeminiFeedbackExplainer(),
    teachingDraftGenerator: GeminiTeachingDraftGenerator(),
    resourceSuggester: GeminiResourceSuggester(),
    practiceQuizGenerator: GeminiPracticeQuizGenerator(),
    materialTranscriber: GeminiMaterialTranscriber(),
    materialTexts: FirestoreMaterialTextStore(db),
    profiles: FirestoreProfileRepository(db),
    aiReports: FirestoreAiReportRepository(
      db,
      ensureSignedIn: authService.ensureParticipant,
    ),
    followUps: FirestoreFollowUpRepository(
      db,
      ensureParticipant: authService.ensureParticipant,
    ),
  );
}

/// The App Check provider for the web app, or null when App Check is off
/// (emulators, or no site key). reCAPTCHA Enterprise ("Fraud Defense"): the
/// classic v3 provider no longer accepts new registrations in the Firebase
/// console. The debug provider is used only when asked for AND in a debug
/// build, so a release build can never ship it.
WebProvider? appCheckWebProvider(
  FirebaseConfig config, {
  required bool debugBuild,
}) {
  if (config.useEmulator) return null;
  if (config.appCheckDebug && debugBuild) return WebDebugProvider();
  if (config.appCheckSiteKey.trim().isEmpty) return null;
  return ReCaptchaEnterpriseProvider(config.appCheckSiteKey.trim());
}
