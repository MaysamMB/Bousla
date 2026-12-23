import 'dart:async';

import 'package:flutter/material.dart';

import 'startup_stage.dart';

/// Shown when starting the app failed or stalled, instead of a loading screen
/// that never ends. Bilingual and self-contained: it runs before the app's
/// own localisation and services exist. The stage and error tell the team
/// where it stopped (no keys or personal data are in them).
class StartupProblemApp extends StatelessWidget {
  const StartupProblemApp(
      {super.key, required this.stage, required this.error});

  final String stage;
  final Object error;

  @override
  Widget build(BuildContext context) {
    // Type names are minified in release builds, so a plain word instead.
    final detail =
        '$stage · ${error is TimeoutException ? 'timeout' : 'error'}';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF34E3B6),
        brightness: Brightness.dark,
      ),
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.wifi_off_rounded, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'تعذّر تشغيل بوصلة الآن. تحقّق من الاتصال ثم أعد المحاولة.',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Bousla could not start. Check the connection and try again.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const ValueKey('startup-retry'),
                    onPressed: reloadPage,
                    icon: const Icon(Icons.refresh),
                    label: const Text('أعد المحاولة · Try again'),
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    detail,
                    key: const ValueKey('startup-detail'),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
