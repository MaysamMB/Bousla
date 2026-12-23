import 'question_generator.dart';

/// Turns a PDF into plain text (AI reads it), so its text can be kept like
/// the text of slides. Errors are [QuestionGenerationException]s.
abstract interface class MaterialTranscriber {
  Future<String> transcribe(MaterialFile pdf);
}

/// What the model is asked: a faithful copy, not a summary.
const transcriptionInstructions = '''
Copy the text of the attached document as plain text, page by page. Start each page with "Page N:" on its own line.
Rules:
1. Keep the words exactly as written, in their original language (Arabic, English or both). Do not translate, summarize, correct or add anything.
2. For tables, write each row on one line with " | " between cells.
3. For pictures or diagrams, copy only the text they show; do not describe them.
4. Answer with the text only.''';
