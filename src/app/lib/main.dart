import 'package:flutter/material.dart';

import 'app.dart';
import 'app_services.dart';
import 'data/firebase/firebase_config.dart';
import 'data/firebase/firebase_services.dart';
import 'shared/startup_problem_app.dart';
import 'shared/startup_stage.dart';

/// Runs on Firebase when a project is configured
/// (`--dart-define-from-file=firebase.env.json`), otherwise on the in-memory
/// repositories, which need no network. Screens are the same either way.
///
/// Startup never waits forever: a step that fails or stalls shows a short
/// message with the step's name, instead of the loading screen staying on.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  reportStartupStage('dart-main');
  final config = FirebaseConfig.fromEnvironment();
  if (!config.isConfigured) {
    runApp(BouslaApp(services: AppServices.inMemory()));
    return;
  }
  var stage = 'firebase';
  try {
    final services = await firebaseServices(
      config,
      onStage: (s) {
        stage = s;
        reportStartupStage(s);
      },
    ).timeout(startupTimeout);
    reportStartupStage('running');
    runApp(BouslaApp(services: services));
  } catch (e) {
    debugPrint('Bousla startup failed at "$stage": $e');
    reportStartupStage('failed:$stage');
    runApp(StartupProblemApp(stage: stage, error: e));
  }
}
