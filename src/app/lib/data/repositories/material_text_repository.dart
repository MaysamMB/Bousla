/// The text of a course file (slides, notes, a PDF read by AI), kept for
/// [MaterialTextStore.keep] after it is uploaded, so questions can be
/// drafted from it again without uploading it again. Only the course owner
/// reads it. The original file is never stored, only its text.
class SavedMaterial {
  const SavedMaterial({
    required this.id,
    required this.name,
    required this.kind,
    required this.text,
    required this.createdAt,
    this.truncated = false,
  });

  final String id;
  final String name;

  /// `pptx`, `docx`, `pdf` or `text`.
  final String kind;
  final String text;
  final DateTime createdAt;

  /// The text was longer than [MaterialTextStore.maxChars] and was cut.
  final bool truncated;

  DateTime get expiresAt => createdAt.add(MaterialTextStore.keep);
}

/// Where course file texts are kept. Expired texts are deleted by the app
/// (Firestore's automatic TTL deletion needs billing, which this project
/// does not have): [list] deletes a course's expired texts, and
/// [deleteExpired] runs when the instructor opens their screens.
abstract interface class MaterialTextStore {
  /// Kept this long after upload, then deleted.
  static const keep = Duration(days: 3);

  /// At most this many characters are kept (a Firestore document holds
  /// 1 MiB at most).
  static const maxChars = 300000;

  Future<void> save(
    String courseId, {
    required String name,
    required String kind,
    required String text,
  });

  /// The course's texts that have not expired, newest last. Expired ones
  /// are deleted on the way.
  Future<List<SavedMaterial>> list(String courseId);

  Future<void> delete(String courseId, String id);

  /// Deletes the expired texts of these courses.
  Future<void> deleteExpired(List<String> courseIds);
}

/// The kind of a file by its name.
String materialKindOf(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.pptx')) return 'pptx';
  if (n.endsWith('.docx')) return 'docx';
  if (n.endsWith('.pdf')) return 'pdf';
  return 'text';
}

/// Development and tests: in memory, with a clock that tests can move.
class InMemoryMaterialTextStore implements MaterialTextStore {
  InMemoryMaterialTextStore({DateTime Function()? now})
      : now = now ?? DateTime.now;

  DateTime Function() now;
  final _byCourse = <String, List<SavedMaterial>>{};
  var _next = 1;

  @override
  Future<void> save(
    String courseId, {
    required String name,
    required String kind,
    required String text,
  }) async {
    final cut = text.length > MaterialTextStore.maxChars;
    (_byCourse[courseId] ??= []).add(SavedMaterial(
      id: 'm${_next++}',
      name: name,
      kind: kind,
      text: cut ? text.substring(0, MaterialTextStore.maxChars) : text,
      createdAt: now(),
      truncated: cut,
    ));
  }

  @override
  Future<List<SavedMaterial>> list(String courseId) async {
    await deleteExpired([courseId]);
    return List.unmodifiable(_byCourse[courseId] ?? const []);
  }

  @override
  Future<void> delete(String courseId, String id) async =>
      _byCourse[courseId]?.removeWhere((m) => m.id == id);

  @override
  Future<void> deleteExpired(List<String> courseIds) async {
    final t = now();
    for (final c in courseIds) {
      _byCourse[c]?.removeWhere((m) => !m.expiresAt.isAfter(t));
    }
  }
}
