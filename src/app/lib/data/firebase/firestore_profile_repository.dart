import 'package:bousla_engine/bousla_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../feedback.dart';
import '../models.dart';
import '../repositories/profile_repository.dart';

/// [ProfileRepository] on Firestore:
///
///   profiles/{uid}                  consent_version, consented_at, created_at
///                                   (+ display_name, avatar: optional)
///   profiles/{uid}/sessions/{code}  course_id, title, concepts, added_at
///                                   (+ handover_id, from another browser)
///   profile_handovers/{random}      session_id, from_uid, created_at
///
/// firebase/firestore.rules lets only the student, with a linked account,
/// read or change these, and only add a session whose feedback was released
/// for them.
class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _db.collection('profiles').doc(uid);

  CollectionReference<Map<String, dynamic>> _sessions(String uid) =>
      _profile(uid).collection('sessions');

  @override
  Future<int?> consentVersion(String uid) async {
    final doc = await _profile(uid).get();
    return doc.data()?['consent_version'] as int?;
  }

  @override
  Future<void> create(String uid,
          {int consentVersion = profileConsentVersion}) =>
      // Merged: agreeing again keeps the student's name and picture.
      _profile(uid).set({
        'consent_version': consentVersion,
        'consented_at': FieldValue.serverTimestamp(),
        'created_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  @override
  Future<void> saveSession(
    String uid,
    Session session,
    StudentFeedback feedback, {
    String? handoverId,
  }) async {
    final doc = _sessions(uid).doc(session.id);
    // Saved before (e.g. an earlier attempt that failed after saving): the
    // rules allow no edits, and it is already there, so there is nothing to
    // do.
    if ((await doc.get()).exists) return;
    await doc.set({
      ...savedSessionToJson(savedSessionFrom(session, feedback)),
      if (handoverId != null) 'handover_id': handoverId,
    });
  }

  @override
  Future<String> createHandover(String sessionId, String fromUid) async {
    // A random id, known only to this browser.
    final doc = _db.collection('profile_handovers').doc();
    await doc.set({
      'session_id': sessionId,
      'from_uid': fromUid,
      'created_at': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  @override
  Future<List<SavedSession>> sessions(String uid) async {
    final snap = await _sessions(uid).get();
    final list = [
      for (final d in snap.docs) savedSessionFromJson(d.id, d.data())
    ];
    list.sort((a, b) {
      final at = a.addedAt, bt = b.addedAt;
      if (at == null || bt == null) return at == null ? 1 : -1;
      return at.compareTo(bt);
    });
    return list;
  }

  @override
  Future<bool> hasSession(String uid, String code) async =>
      (await _sessions(uid).doc(code).get()).exists;

  @override
  Future<void> removeSession(String uid, String code) =>
      _sessions(uid).doc(code).delete();

  @override
  Future<ProfileInfo> info(String uid) async {
    final d = (await _profile(uid).get()).data() ?? const {};
    return cleanProfileInfo(ProfileInfo(
      displayName: d['display_name'] as String?,
      avatar: (d['avatar'] as num?)?.toInt(),
    ));
  }

  @override
  Future<void> updateInfo(String uid, ProfileInfo info) {
    final clean = cleanProfileInfo(info);
    // Only these two fields: the consent record is not touched.
    return _profile(uid).update({
      'display_name': clean.displayName ?? FieldValue.delete(),
      'avatar': clean.avatar ?? FieldValue.delete(),
    });
  }

  @override
  Future<void> delete(String uid) async {
    final snap = await _sessions(uid).get();
    final batch = _db.batch();
    for (final d in snap.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_profile(uid));
    await batch.commit();
  }
}

Map<String, dynamic> savedSessionToJson(SavedSession s) => {
      'course_id': s.courseId,
      'title': s.title == null ? null : {'ar': s.title!.ar, 'en': s.title!.en},
      'concepts': [
        for (final c in s.concepts)
          {
            'id': c.conceptId,
            'name': {'ar': c.name.ar, 'en': c.name.en},
            'state': c.state.name,
            'attempts': c.attempts,
            'correct': c.correct,
          },
      ],
      if (s.feedback case final f?) 'feedback': savedFeedbackToJson(f),
      'added_at': FieldValue.serverTimestamp(),
    };

/// Only what the profile shows: the keys the security rules use for
/// follow-ups (review and reassessment lists) stay with the session.
Map<String, dynamic> savedFeedbackToJson(StudentFeedback f) => {
      for (final e in f.toJson().entries)
        if (!const {
          'review_concept_ids',
          'reassessment_questions',
          'reassessment_question_keys',
        }.contains(e.key))
          e.key: e.value,
    };

SavedSession savedSessionFromJson(String code, Map<String, dynamic> j) {
  LocalizedText? text(Object? v) => v is Map
      ? LocalizedText(ar: '${v['ar'] ?? ''}', en: '${v['en'] ?? ''}')
      : null;
  return SavedSession(
    code: code,
    courseId: j['course_id'] as String? ?? '',
    title: text(j['title']),
    addedAt: (j['added_at'] as Timestamp?)?.toDate(),
    feedback: j['feedback'] is Map
        ? StudentFeedback.fromJson(
            Map<String, dynamic>.from(j['feedback'] as Map))
        : null,
    concepts: [
      for (final c in (j['concepts'] as List? ?? const []))
        if (c is Map)
          SavedConcept(
            conceptId: '${c['id']}',
            name: text(c['name']) ??
                LocalizedText(ar: '${c['id']}', en: '${c['id']}'),
            state: MasteryState.values.firstWhere(
              (s) => s.name == c['state'],
              orElse: () => MasteryState.insufficientEvidence,
            ),
            attempts: (c['attempts'] as num?)?.toInt() ?? 0,
            correct: (c['correct'] as num?)?.toInt() ?? 0,
          ),
    ],
  );
}
