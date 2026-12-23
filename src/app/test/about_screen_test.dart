import 'package:bousla_app/app.dart';
import 'package:bousla_app/app_services.dart';
import 'package:bousla_app/features/home/about_screen.dart';
import 'package:bousla_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home opens About: the award and the team', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = AppServices.inMemory(initialLocale: const Locale('en'));
    await tester.pumpWidget(BouslaApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-about')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.text('Third place: Educathon 2026'), findsOneWidget);
    for (final name in [
      'Maysam Baradiya',
      'Yasmeen Alnatsheh',
      'Leena Aldaghaghma',
      'Suha Altamimi',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Computer Science'), findsOneWidget);
    expect(find.text('Computer Science / Minor in Data Science & AI'),
        findsNWidgets(3));
    // Maysam's own photo; initials for the others.
    expect(find.byKey(const ValueKey('photo-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-1')), findsNothing);
    // The other language's name is shown under each one.
    expect(find.text('ميسم برادعيه'), findsOneWidget);
  });

  testWidgets('each LinkedIn button opens that person\'s page, in Arabic too',
      (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    final services = AppServices.inMemory(initialLocale: const Locale('ar'));
    await tester.pumpWidget(ServicesScope(
      services: services,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: AboutScreen(openLink: opened.add),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('المركز الثالث: إديوكاثون 2026'), findsOneWidget);
    for (var i = 0; i < bouslaTeam.length; i++) {
      await tester.ensureVisible(find.byKey(ValueKey('linkedin-$i')));
      await tester.tap(find.byKey(ValueKey('linkedin-$i')));
    }
    expect(opened, [for (final m in bouslaTeam) m.linkedIn]);
    expect(opened, everyElement(startsWith('https://www.linkedin.com/in/')));
  });
}
