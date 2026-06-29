import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/task_category.dart';
import '../models/ai_plan_draft_item.dart';

class AiPlanService {
  AiPlanService._();

  static final AiPlanService instance = AiPlanService._();

  static const String _region = 'me-west1';
  static const int _maxDraftTasks = 10;

  Future<AiPlanChatDecision> assessChat({
    required List<AiPlanChatMessage> messages,
    required AppSettings settings,
    required List<TaskCategory> existingCategories,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: _region)
        .httpsCallable(
          'assessAiPlanChat',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 55)),
        );

    final HttpsCallableResult<dynamic> response;
    try {
      response = await callable.call({
        'messages': messages
            .map((message) => {'role': message.role, 'text': message.text})
            .toList(growable: false),
        'personalPreference': settings.defaultAiPlanPersonalPreference.trim(),
        'defaultWorkSeconds': settings.defaultAiPlanSessionSeconds,
        'defaultBreakSeconds': settings.defaultAiPlanBreakSeconds,
        'nowEpochMillis': DateTime.now().millisecondsSinceEpoch,
        'timeZoneOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
        'categories': existingCategories
            .map((category) => category.name)
            .where((name) => name.trim().isNotEmpty)
            .take(20)
            .toList(growable: false),
      });
    } on FirebaseFunctionsException catch (error) {
      throw AiPlanGenerationException(_messageForFunctionsError(error));
    }

    final responseMap = _asStringKeyedMap(response.data);
    if (responseMap == null) {
      throw const AiPlanGenerationException('AI response was empty.');
    }
    return AiPlanChatDecision.fromMap(responseMap);
  }

  Future<AiPlanResult> generatePlan({
    required String tasksInput,
    required String deadlineAnswer,
    required String overridesAnswer,
    required String additionalContext,
    required AppSettings settings,
    required List<TaskCategory> existingCategories,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: _region)
        .httpsCallable(
          'generateAiPlan',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
        );
    final planStart = DateTime.now();

    final HttpsCallableResult<dynamic> response;
    try {
      response = await callable.call({
        'tasksInput': tasksInput.trim(),
        'deadlineAnswer': deadlineAnswer.trim(),
        'overridesAnswer': overridesAnswer.trim(),
        'additionalContext': additionalContext.trim(),
        'personalPreference': settings.defaultAiPlanPersonalPreference.trim(),
        'defaultWorkSeconds': settings.defaultAiPlanSessionSeconds,
        'defaultBreakSeconds': settings.defaultAiPlanBreakSeconds,
        'nowEpochMillis': planStart.millisecondsSinceEpoch,
        'timeZoneOffsetMinutes': planStart.timeZoneOffset.inMinutes,
        'categories': existingCategories
            .map((category) => category.name)
            .where((name) => name.trim().isNotEmpty)
            .take(20)
            .toList(growable: false),
      });
    } on FirebaseFunctionsException catch (error) {
      throw AiPlanGenerationException(_messageForFunctionsError(error));
    }

    final responseMap = _asStringKeyedMap(response.data);
    if (responseMap == null) {
      throw const AiPlanGenerationException('AI response was empty.');
    }

    final rawTasks = responseMap['tasks'];
    if (rawTasks is! List || rawTasks.isEmpty) {
      throw const AiPlanGenerationException('AI did not return draft tasks.');
    }

    final categoryIdsByNameLower = <String, String>{
      for (final category in existingCategories)
        category.name.trim().toLowerCase(): category.id,
    };

    final items = <AiPlanDraftItem>[];
    for (
      var index = 0;
      index < rawTasks.length && index < _maxDraftTasks;
      index++
    ) {
      final rawTask = _asStringKeyedMap(rawTasks[index]);
      if (rawTask == null) continue;

      final title = _readText(rawTask['title']);
      if (title.isEmpty) continue;

      final workSeconds = _readWorkSeconds(
        rawTask,
        fallbackSeconds: settings.defaultAiPlanSessionSeconds,
      );
      final startOffsetMinutes = _readInt(
        rawTask['startOffsetMinutes'],
        index *
            ((workSeconds + settings.defaultAiPlanBreakSeconds) / 60).ceil(),
      ).clamp(0, 14 * 24 * 60);
      final startAt = planStart.add(Duration(minutes: startOffsetMinutes));
      final endAt = startAt.add(Duration(seconds: workSeconds));
      final deadlineAt = _readDeadlineAt(
        rawTask['deadlineOffsetMinutes'],
        planStart,
      );

      final categoryId = await _resolveCategoryIdByName(
        categoryName: _readText(rawTask['categoryName']),
        categoryIdsByNameLower: categoryIdsByNameLower,
      );

      items.add(
        AiPlanDraftItem(
          id: 'ai_${DateTime.now().microsecondsSinceEpoch}_$index',
          title: title,
          description: _readText(rawTask['description']),
          startAt: startAt,
          endAt: endAt,
          workTimeSeconds: workSeconds,
          categoryId: categoryId,
          deadlineAt: deadlineAt,
        ),
      );
    }

    if (items.isEmpty) {
      throw const AiPlanGenerationException(
        'AI draft did not include any usable tasks.',
      );
    }
    return AiPlanResult(
      planNote: _readText(responseMap['planNote']),
      tasks: items,
    );
  }

  Future<String> _resolveCategoryIdByName({
    required String categoryName,
    required Map<String, String> categoryIdsByNameLower,
  }) async {
    final normalizedName = categoryName.trim().isEmpty
        ? kDefaultCategoryName
        : categoryName.trim();
    final key = normalizedName.toLowerCase();
    final existing = categoryIdsByNameLower[key];
    if (existing != null) return existing;

    final created = await CategoryService.instance.createCategory(
      normalizedName,
    );
    categoryIdsByNameLower[key] = created.id;
    return created.id;
  }

  int _readWorkSeconds(
    Map<String, dynamic> rawTask, {
    required int fallbackSeconds,
  }) {
    final seconds = _readInt(rawTask['workTimeSeconds'], 0);
    if (seconds > 0) return seconds.clamp(5 * 60, 8 * 60 * 60);

    final minutes = _readInt(rawTask['workTimeMinutes'], 0);
    if (minutes > 0) return (minutes * 60).clamp(5 * 60, 8 * 60 * 60);

    return max(5 * 60, fallbackSeconds).clamp(5 * 60, 8 * 60 * 60);
  }

  DateTime? _readDeadlineAt(dynamic value, DateTime planStart) {
    if (value == null) return null;
    final minutes = _readInt(value, -1);
    if (minutes < 0) return null;
    return planStart.add(Duration(minutes: minutes.clamp(0, 30 * 24 * 60)));
  }

  String _readText(dynamic value) {
    if (value is! String) return '';
    return value.trim();
  }

  int _readInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  Map<String, dynamic>? _asStringKeyedMap(dynamic value) {
    if (value is! Map) return null;
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) continue;
      result[key] = entry.value;
    }
    return result;
  }

  String _messageForFunctionsError(FirebaseFunctionsException error) {
    switch (error.code) {
      case 'unauthenticated':
        return 'Sign in again before using Plan with AI.';
      case 'resource-exhausted':
        return error.message ?? 'AI planning limit reached. Try again later.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'AI planning is taking too long. Check your connection and try again.';
      case 'failed-precondition':
        return error.message ?? 'AI planning is not configured yet.';
      case 'invalid-argument':
        return error.message ?? 'Add a little more detail before planning.';
      case 'internal':
        return 'AI planning is temporarily unavailable. Try again in a moment.';
      default:
        return error.message ?? 'Could not continue AI planning.';
    }
  }
}

class AiPlanResult {
  const AiPlanResult({required this.planNote, required this.tasks});

  final String planNote;
  final List<AiPlanDraftItem> tasks;
}

class AiPlanChatMessage {
  const AiPlanChatMessage({required this.role, required this.text});

  final String role;
  final String text;
}

class AiPlanChatDecision {
  const AiPlanChatDecision({
    required this.hasEnoughInformation,
    required this.assistantMessage,
    required this.tasksInput,
    required this.deadlineAnswer,
    required this.overridesAnswer,
    required this.additionalContext,
  });

  factory AiPlanChatDecision.fromMap(Map<String, dynamic> map) {
    String readText(String key) {
      final value = map[key];
      if (value is! String) return '';
      return value.trim();
    }

    return AiPlanChatDecision(
      hasEnoughInformation: map['hasEnoughInformation'] == true,
      assistantMessage: readText('assistantMessage'),
      tasksInput: readText('tasksInput'),
      deadlineAnswer: readText('deadlineAnswer'),
      overridesAnswer: readText('overridesAnswer'),
      additionalContext: readText('additionalContext'),
    );
  }

  final bool hasEnoughInformation;
  final String assistantMessage;
  final String tasksInput;
  final String deadlineAnswer;
  final String overridesAnswer;
  final String additionalContext;
}

class AiPlanGenerationException implements Exception {
  const AiPlanGenerationException(this.message);

  final String message;

  @override
  String toString() => message;
}
