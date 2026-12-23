import 'package:cloud_firestore/cloud_firestore.dart';

import '../repositories/material_text_repository.dart';

/// `courses/{courseId}/material_texts/{id}`: owner only (security rules).
/// `created_at` is the server time; a text expires
/// [MaterialTextStore.keep] after it.
class FirestoreMaterialTextStore implements MaterialTextStore {
  FirestoreMaterialTextStore(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String courseId) =>
      _db.collection('courses').doc(courseId).collection('material_texts');

  @override
  Future<void> save(
    String courseId, {
    required String name,
    required String kind,
    required String text,
  }) async {
    await _col(courseId)
        .add(materialTextToJson(name: name, kind: kind, text: text));
  }

  @override
  Future<List<SavedMaterial>> list(String courseId) async {
    final snap = await _col(courseId).orderBy('created_at').get();
    final now = DateTime.now();
    final live = <SavedMaterial>[];
    for (final d in snap.docs) {
      final m = savedMaterialFromJson(d.id, d.data());
      if (m == null) continue;
      if (m.expiresAt.isAfter(now)) {
        live.add(m);
      } else {
        await d.reference.delete();
      }
    }
    return live;
  }

  @override
  Future<void> delete(String courseId, String id) =>
      _col(courseId).doc(id).delete();

  @override
  Future<void> deleteExpired(List<String> courseIds) async {
    final cutoff = Timestamp.fromDate(
      DateTime.now().subtract(MaterialTextStore.keep),
    );
    for (final c in courseIds) {
      final old =
          await _col(c).where('created_at', isLessThanOrEqualTo: cutoff).get();
      for (final d in old.docs) {
        await d.reference.delete();
      }
    }
  }
}

Map<String, Object?> materialTextToJson({
  required String name,
  required String kind,
  required String text,
}) {
  final cut = text.length > MaterialTextStore.maxChars;
  return {
    'name': name.length > 200 ? name.substring(0, 200) : name,
    'kind': kind,
    'text': cut ? text.substring(0, MaterialTextStore.maxChars) : text,
    'truncated': cut,
    'created_at': FieldValue.serverTimestamp(),
  };
}

/// Null while the server time is not set yet, or when malformed.
SavedMaterial? savedMaterialFromJson(String id, Map<String, dynamic> j) {
  final at = j['created_at'];
  if (at is! Timestamp || j['text'] is! String) return null;
  return SavedMaterial(
    id: id,
    name: j['name'] as String? ?? '',
    kind: j['kind'] as String? ?? 'text',
    text: j['text'] as String,
    createdAt: at.toDate(),
    truncated: j['truncated'] == true,
  );
}
