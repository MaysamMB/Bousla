import 'question_generator.dart';

/// The course files the instructor used in this browser tab (to propose
/// topics or draft questions), so they can be used again without choosing
/// them again. Kept in memory only: nothing is stored, and a reload or a
/// closed tab forgets them, as the privacy note promises.
class RecentMaterials {
  /// The most files kept per course (the newest).
  static const perCourse = 6;

  final _byCourse = <String, List<MaterialFile>>{};

  /// Adds [file] to [courseId]'s files; a file with the same name replaces
  /// the older one.
  void add(String courseId, MaterialFile file) {
    final list = _byCourse.putIfAbsent(courseId, () => [])
      ..removeWhere((f) => f.name == file.name)
      ..add(file);
    if (list.length > perCourse) list.removeRange(0, list.length - perCourse);
  }

  /// [courseId]'s files, oldest first.
  List<MaterialFile> of(String courseId) =>
      List.unmodifiable(_byCourse[courseId] ?? const []);

  /// Forgets a course's files (e.g. the course was deleted).
  void forget(String courseId) => _byCourse.remove(courseId);
}
