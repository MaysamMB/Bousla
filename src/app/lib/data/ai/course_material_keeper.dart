import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../app_services.dart';
import '../repositories/material_text_repository.dart';
import 'question_generator.dart';

/// Remembers a course file: at once in this tab ([AppServices.recentMaterials])
/// and, as text, for [MaterialTextStore.keep] ([AppServices.materialTexts]).
/// Slides, Word and text files are text already; a PDF is read by AI first
/// (one more AI request), and stays in this tab only if that fails.
/// Returns whether the text was kept.
Future<bool> keepCourseMaterial(
  AppServices services,
  String courseId,
  MaterialFile file,
) async {
  services.recentMaterials.add(courseId, file);
  try {
    final String text;
    if (file.mimeType == 'application/pdf') {
      final transcriber = services.materialTranscriber;
      if (transcriber == null) return false;
      text = await transcriber.transcribe(file);
    } else {
      text = utf8.decode(file.bytes, allowMalformed: true);
    }
    if (text.trim().isEmpty) return false;
    await services.materialTexts.save(
      courseId,
      name: file.name,
      kind: materialKindOf(file.name),
      text: text,
    );
    return true;
  } catch (e) {
    debugPrint('Bousla: could not keep the text of ${file.name}: $e');
    return false;
  }
}
