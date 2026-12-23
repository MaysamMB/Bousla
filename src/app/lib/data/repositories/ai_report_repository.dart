/// A report someone sends when an AI feature failed, so the team can see
/// what goes wrong in real use. It carries only what describes the
/// failure: which feature, the kind of problem, the technical message
/// (keys removed, shortened), the app language, who sent it (instructor or
/// student) and an optional comment. Never the file, answers, names or the
/// sender's account ID.
class AiReport {
  const AiReport({
    required this.feature,
    required this.problem,
    required this.role,
    required this.language,
    this.detail,
    this.comment = '',
  });

  /// e.g. `question_drafting`, `course_topics`, `follow_up_quiz`.
  final String feature;

  /// The kind of failure, e.g. `busy`, `dailyQuota`, `unknown`.
  final String problem;

  /// `instructor` or `student`.
  final String role;

  /// The app language when it failed: `ar` or `en`.
  final String language;

  /// The technical message, cleaned with [cleanAiDetail].
  final String? detail;

  /// What the sender adds in their own words.
  final String comment;

  static const maxDetail = 600;
  static const maxComment = 1000;
}

/// Removes anything that looks like an API key and shortens the message.
String? cleanAiDetail(String? detail) {
  if (detail == null || detail.trim().isEmpty) return null;
  final clean = detail
      .replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{20,}'), '[key]')
      .replaceAll(RegExp(r'[Kk]ey=[^&\s]+'), 'key=[key]')
      .trim();
  return clean.length <= AiReport.maxDetail
      ? clean
      : clean.substring(0, AiReport.maxDetail);
}

abstract interface class AiReportRepository {
  Future<void> send(AiReport report);
}

/// Development and tests: keeps the reports in memory.
class InMemoryAiReportRepository implements AiReportRepository {
  final sent = <AiReport>[];

  @override
  Future<void> send(AiReport report) async => sent.add(report);
}
