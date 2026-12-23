import 'dart:convert';

import 'package:bousla_engine/bousla_engine.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../ai/model_retry.dart';
import '../ai/question_generator.dart';
import '../ai/topic_generator.dart';
import 'gemini_question_generator.dart';

/// [TopicGenerator] on Gemini through Firebase AI Logic, with the same
/// models, fallback and error handling as question drafting. The material
/// is sent with the request and not stored.
class GeminiTopicGenerator implements TopicGenerator {
  GeminiTopicGenerator({String? model, String? fallback})
      : _models = [
          model ?? GeminiQuestionGenerator.defaultModel,
          if ((fallback ?? GeminiQuestionGenerator.fallbackModel).isNotEmpty)
            fallback ?? GeminiQuestionGenerator.fallbackModel,
        ],
        _lastModel = model ?? GeminiQuestionGenerator.defaultModel;

  final List<String> _models;
  String _lastModel;

  @override
  String get modelName => _lastModel;

  @override
  Future<TopicParseResult> proposeTopics({
    required MaterialFile material,
    required int maxTopics,
    List<LocalizedText> knownTopics = const [],
  }) async {
    if (material.bytes.length > MaterialFile.maxBytes) {
      throw const QuestionGenerationException(GenerationProblem.fileTooLarge);
    }
    final Part materialPart = switch (material.mimeType) {
      'application/pdf' => InlineDataPart('application/pdf', material.bytes),
      'text/plain' => TextPart(
          'MATERIAL (${material.name}):\n'
          '${utf8.decode(material.bytes, allowMalformed: true)}',
        ),
      _ => throw const QuestionGenerationException(
          GenerationProblem.unsupportedFile,
        ),
    };
    final prompt = [
      Content.multi([
        TextPart(buildTopicDraftingInstructions(
          maxTopics: maxTopics,
          knownTopics: knownTopics,
        )),
        materialPart,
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
      call: (name) async {
        final r = await withGeminiErrors(() => _request(name, prompt));
        _lastModel = name;
        return r;
      },
    );
    final text = response.text;
    if (text == null || text.trim().isEmpty) {
      throw const QuestionGenerationException(GenerationProblem.emptyAnswer);
    }
    return parseTopicDrafts(text, maxCount: maxTopics);
  }

  Future<GenerateContentResponse> _request(
    String name,
    List<Content> prompt,
  ) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: name,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseJsonSchema: topicDraftingJsonSchema(),
        temperature: 0.3,
      ),
    );
    try {
      final r = await model
          .generateContent(prompt)
          .timeout(GeminiQuestionGenerator.draftTimeout);
      debugPrint('Bousla AI topics: $name answered');
      return r;
    } on Object catch (e) {
      debugPrint('Bousla AI topics: $name failed: $e');
      rethrow;
    }
  }
}
