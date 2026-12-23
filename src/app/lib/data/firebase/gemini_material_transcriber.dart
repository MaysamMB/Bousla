import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../ai/material_transcriber.dart';
import '../ai/model_retry.dart';
import '../ai/question_generator.dart';
import 'gemini_question_generator.dart';

/// [MaterialTranscriber] on Gemini through Firebase AI Logic, with the same
/// models, fallback and error handling as question drafting.
class GeminiMaterialTranscriber implements MaterialTranscriber {
  GeminiMaterialTranscriber()
      : _models = [
          GeminiQuestionGenerator.defaultModel,
          if (GeminiQuestionGenerator.fallbackModel.isNotEmpty)
            GeminiQuestionGenerator.fallbackModel,
        ];

  final List<String> _models;

  @override
  Future<String> transcribe(MaterialFile pdf) async {
    if (pdf.mimeType != 'application/pdf') {
      throw const QuestionGenerationException(
        GenerationProblem.unsupportedFile,
      );
    }
    final prompt = [
      Content.multi([
        TextPart(transcriptionInstructions),
        InlineDataPart('application/pdf', pdf.bytes),
      ]),
    ];
    final response = await callWithModelFallback(
      models: _models,
      isBusy: (e) =>
          e is QuestionGenerationException &&
          (e.problem == GenerationProblem.busy ||
              e.problem == GenerationProblem.quota ||
              e.problem == GenerationProblem.dailyQuota),
      retryable: (e) =>
          e is QuestionGenerationException &&
          e.problem != GenerationProblem.dailyQuota,
      retryAfter: (e) =>
          e is QuestionGenerationException ? retryDelayFrom(e.detail) : null,
      moveOn: isGeminiTimeout,
      call: (name) => withGeminiErrors(() async {
        final model = FirebaseAI.googleAI().generativeModel(
          model: name,
          generationConfig: GenerationConfig(temperature: 0),
        );
        final r = await model
            .generateContent(prompt)
            .timeout(GeminiQuestionGenerator.draftTimeout);
        debugPrint('Bousla AI transcription: $name answered');
        return r;
      }),
    );
    final text = response.text;
    if (text == null || text.trim().isEmpty) {
      throw const QuestionGenerationException(GenerationProblem.emptyAnswer);
    }
    return text.trim();
  }
}
