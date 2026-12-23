import 'package:bousla_app/app_services.dart';
import 'package:bousla_app/data/firebase/firestore_ai_report_repository.dart';
import 'package:bousla_app/data/repositories/ai_report_repository.dart';
import 'package:bousla_app/l10n/app_localizations.dart';
import 'package:bousla_app/shared/widgets/ai_report_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Failing implements AiReportRepository {
  @override
  Future<void> send(AiReport report) async => throw Exception('offline');
}

Widget _app(AppServices services, {Locale locale = const Locale('en')}) =>
    ServicesScope(
      services: services,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: AiReportButton(
            feature: 'question_drafting',
            problem: 'unknown',
            role: 'student',
            detail:
                'POST https://x/v1?key=AIzaSyA1234567890abcdefghijklmnopqrstu '
                'failed: API key AIzaSyA1234567890abcdefghijklmnopqrstu',
          ),
        ),
      ),
    );

void main() {
  test('cleanAiDetail removes keys and shortens', () {
    expect(cleanAiDetail(null), isNull);
    expect(cleanAiDetail('  '), isNull);
    final clean = cleanAiDetail(
        'x?key=AIzaSyA1234567890abcdefghijklmnopqrstu&y=1 AIzaSyB1234567890abcdefghijklmnopqrst')!;
    expect(clean, isNot(contains('AIza')));
    expect(cleanAiDetail('a' * 2000)!.length, AiReport.maxDetail);
  });

  test('the stored report has no account ID and only its fields', () {
    final json = aiReportToJson(const AiReport(
      feature: 'course_topics',
      problem: 'busy',
      role: 'instructor',
      language: 'ar',
      comment: '  رفعت ملف بوربوينت  ',
    ));
    expect(json.keys.toSet(),
        {'feature', 'problem', 'role', 'language', 'comment', 'created_at'});
    expect(json['comment'], 'رفعت ملف بوربوينت');
  });

  testWidgets('a report is sent with a comment, without keys', (tester) async {
    final reports = InMemoryAiReportRepository();
    final services = AppServices.inMemory(initialLocale: const Locale('en'));
    final scoped = AppServices(
      content: services.content,
      sessions: services.sessions,
      aiReports: reports,
    );
    await tester.pumpWidget(_app(scoped));
    await tester.tap(find.byKey(const ValueKey('ai-report-question_drafting')));
    await tester.pumpAndSettle();
    // The dialog shows what is sent, keys already removed.
    expect(find.textContaining('does not send your files'), findsOneWidget);
    expect(find.textContaining('AIza'), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('ai-report-comment')), 'Uploaded slides');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-report-send')));
    await tester.pumpAndSettle();

    final r = reports.sent.single;
    expect(r.feature, 'question_drafting');
    expect(r.role, 'student');
    expect(r.language, 'en');
    expect(r.comment, 'Uploaded slides');
    expect(r.detail, isNot(contains('AIza')));
    expect(find.text('Thank you. The team received it.'), findsOneWidget);
  });

  testWidgets('a failed send says so and keeps the dialog open', (
    tester,
  ) async {
    final base = AppServices.inMemory();
    await tester.pumpWidget(_app(
      AppServices(
        content: base.content,
        sessions: base.sessions,
        aiReports: _Failing(),
      ),
      locale: const Locale('ar'),
    ));
    await tester.tap(find.text('أرسل ملاحظة عن هذه المشكلة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-report-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر الإرسال'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-report-send')), findsOneWidget);
  });
}
