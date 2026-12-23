import 'package:cloud_firestore/cloud_firestore.dart';

import '../repositories/ai_report_repository.dart';

/// Reports go to `ai_reports`: anyone signed in (students anonymously)
/// may add one; nobody can read them from the app. The team reads them in
/// the Firebase console.
class FirestoreAiReportRepository implements AiReportRepository {
  FirestoreAiReportRepository(this._db, {required this.ensureSignedIn});

  final FirebaseFirestore _db;
  final Future<String> Function() ensureSignedIn;

  @override
  Future<void> send(AiReport report) async {
    await ensureSignedIn();
    await _db.collection('ai_reports').add(aiReportToJson(report));
  }
}

Map<String, Object?> aiReportToJson(AiReport r) => {
      'feature': r.feature,
      'problem': r.problem,
      'role': r.role,
      'language': r.language,
      if (cleanAiDetail(r.detail) case final d?) 'detail': d,
      if (r.comment.trim().isNotEmpty)
        'comment': r.comment.trim().length > AiReport.maxComment
            ? r.comment.trim().substring(0, AiReport.maxComment)
            : r.comment.trim(),
      'created_at': FieldValue.serverTimestamp(),
    };
