import 'dart:math';

import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_settings_store.dart';
import '../models/ai_plan_draft_item.dart';
import 'ai_plan_draft_screen.dart';

class AiPlannerChatScreen extends StatefulWidget {
  const AiPlannerChatScreen({super.key});

  @override
  State<AiPlannerChatScreen> createState() => _AiPlannerChatScreenState();
}

class _AiPlannerChatScreenState extends State<AiPlannerChatScreen> {
  final TextEditingController _composerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<_ChatMessage> _messages = <_ChatMessage>[];

  int _stage = 0;
  String _tasksAnswer = '';
  String _deadlineAnswer = '';
  String _overridesAnswer = '';

  bool _isGenerating = false;

  bool get _isReadyToSubmit => _stage >= 3 && _tasksAnswer.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _seedConversation();
  }

  @override
  void dispose() {
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _seedConversation() {
    _messages.add(
      const _ChatMessage.ai('Hi! I can help you build a task plan.'),
    );
    _messages.add(
      const _ChatMessage.ai(
        'What are the task(s) you want to do? '
        'You can send multiple unrelated tasks (for example, one task per line).',
      ),
    );
  }

  void _showMessage(String text, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: isError
              ? Theme.of(context).colorScheme.errorContainer
              : null,
        ),
      );
  }

  void _sendMessage([String? quickValue]) {
    final text = (quickValue ?? _composerController.text).trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(_ChatMessage.user(text));
      _composerController.clear();
      _consumeAnswer(text);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _consumeAnswer(String answer) {
    switch (_stage) {
      case 0:
        _tasksAnswer = answer;
        _messages.add(
          const _ChatMessage.ai(
            'Great. Is there a deadline for any of these tasks? '
            'You can answer per task or say "no deadline".',
          ),
        );
        _stage = 1;
      case 1:
        _deadlineAnswer = answer;
        final defaults = AppSettingsStore.instance.settings;
        final totalEstimateSeconds = _estimateTotalSeconds(
          taskCount: _extractTaskTitles(_tasksAnswer).length,
          defaultWorkSeconds: defaults.defaultAiPlanSessionSeconds,
        );
        _messages.add(
          _ChatMessage.ai(
            'Estimated overall work time: ${_formatDuration(totalEstimateSeconds)}.\n'
            'Current defaults: work ${_formatDuration(defaults.defaultAiPlanSessionSeconds)}, '
            'break ${_formatDuration(defaults.defaultAiPlanBreakSeconds)}.\n'
            'Do you want different values for these tasks? '
            'You can give different start/work/break per task.',
          ),
        );
        _stage = 2;
      case 2:
        _overridesAnswer = answer;
        _messages.add(
          const _ChatMessage.ai(
            'Perfect. I have what I need. Press "Suggest Plan" to generate your draft tasks.',
          ),
        );
        _stage = 3;
      default:
        _messages.add(
          const _ChatMessage.ai(
            'I am ready. Press "Suggest Plan" when you want to continue.',
          ),
        );
    }
  }

  Future<void> _generatePlan() async {
    if (!_isReadyToSubmit) {
      _showMessage('Finish the chat prompts first.', isError: true);
      return;
    }

    setState(() {
      _isGenerating = true;
    });

    try {
      await CategoryService.instance.ensureDefaultCategory();
      final existingCategories = await CategoryService.instance
          .watchCategories()
          .first;
      final settings = AppSettingsStore.instance.settings;
      final planContext = [
        if (_deadlineAnswer.trim().isNotEmpty)
          'Deadlines: ${_deadlineAnswer.trim()}',
        if (_overridesAnswer.trim().isNotEmpty)
          'Overrides: ${_overridesAnswer.trim()}',
      ].join(' • ');

      final plan = await _buildMockPlan(
        tasksInput: _tasksAnswer,
        contextText: planContext,
        deadlineAnswer: _deadlineAnswer,
        existingCategories: existingCategories,
        settings: settings,
      );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              AiPlanDraftScreen(goal: _tasksAnswer, initialDraft: plan),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not create AI draft plan.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<List<AiPlanDraftItem>> _buildMockPlan({
    required String tasksInput,
    required String contextText,
    required String deadlineAnswer,
    required List<TaskCategory> existingCategories,
    required AppSettings settings,
  }) async {
    final now = DateTime.now();
    final aligned = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      (now.minute ~/ 5) * 5,
    );
    final planStart = aligned.add(const Duration(minutes: 5));

    final sessionSeconds = settings.defaultAiPlanSessionSeconds;
    final breakSeconds = settings.defaultAiPlanBreakSeconds;
    final baseStepSeconds = max(5 * 60, sessionSeconds);

    final includeContext = contextText.trim().isNotEmpty;
    final contextSuffix = includeContext ? ' (${contextText.trim()})' : '';

    final tasks = _buildMockDraftTitles(_extractTaskTitles(tasksInput));
    final steps = tasks
        .map((title) => '$title$contextSuffix')
        .toList(growable: false);

    final categoryIdsByNameLower = <String, String>{
      for (final category in existingCategories)
        category.name.trim().toLowerCase(): category.id,
    };

    final items = <AiPlanDraftItem>[];
    for (var index = 0; index < steps.length; index++) {
      final stepStart = planStart.add(
        Duration(seconds: index * (baseStepSeconds + breakSeconds)),
      );
      final stepEnd = stepStart.add(Duration(seconds: baseStepSeconds));
      final deadline = _inferredDeadlineFromTarget(
        stepEnd: stepEnd,
        targetAnswer: deadlineAnswer,
      );
      final categoryName = _inferCategoryName(
        goal: tasksInput,
        stepTitle: steps[index],
        context: contextText,
      );
      final categoryId = await _resolveCategoryIdByName(
        categoryName: categoryName,
        categoryIdsByNameLower: categoryIdsByNameLower,
      );
      items.add(
        AiPlanDraftItem(
          id: 'ai_${DateTime.now().microsecondsSinceEpoch}_$index',
          title: steps[index],
          description: _mockDescriptionFor(
            stepTitle: steps[index],
            contextText: contextText,
          ),
          startAt: stepStart,
          endAt: stepEnd,
          workTimeSeconds: baseStepSeconds,
          categoryId: categoryId,
          deadlineAt: deadline,
        ),
      );
    }
    return items;
  }

  Future<String> _resolveCategoryIdByName({
    required String categoryName,
    required Map<String, String> categoryIdsByNameLower,
  }) async {
    final key = categoryName.trim().toLowerCase();
    final existing = categoryIdsByNameLower[key];
    if (existing != null) return existing;
    final created = await CategoryService.instance.createCategory(categoryName);
    categoryIdsByNameLower[key] = created.id;
    return created.id;
  }

  String _inferCategoryName({
    required String goal,
    required String stepTitle,
    required String context,
  }) {
    final text =
        '${goal.toLowerCase()} ${stepTitle.toLowerCase()} ${context.toLowerCase()}';
    if (_containsAny(text, const [
      'plan',
      'scope',
      'roadmap',
      'prepare',
      'outline',
    ])) {
      return 'Planning';
    }
    if (_containsAny(text, const [
      'exam',
      'quiz',
      'course',
      'study',
      'assignment',
      'homework',
      'lecture',
    ])) {
      return 'Study';
    }
    if (_containsAny(text, const [
      'code',
      'debug',
      'develop',
      'build',
      'implement',
      'project',
      'app',
    ])) {
      return 'Project';
    }
    if (_containsAny(text, const [
      'email',
      'meeting',
      'schedule',
      'admin',
      'document',
      'form',
    ])) {
      return 'Admin';
    }
    if (_containsAny(text, const [
      'health',
      'gym',
      'workout',
      'sleep',
      'rest',
      'walk',
    ])) {
      return 'Health';
    }
    if (_containsAny(text, const [
      'review',
      'next step',
      'retro',
      'reflection',
      'wrap-up',
    ])) {
      return 'Review';
    }
    return kDefaultCategoryName;
  }

  bool _containsAny(String text, List<String> tokens) {
    for (final token in tokens) {
      if (text.contains(token)) return true;
    }
    return false;
  }

  DateTime? _inferredDeadlineFromTarget({
    required DateTime stepEnd,
    required String targetAnswer,
  }) {
    final normalized = targetAnswer.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (_containsAny(normalized, const ['no', 'none', 'not sure', 'n/a'])) {
      return null;
    }
    // In the current mock planner, we keep a simple fallback deadline near each step.
    return stepEnd.add(const Duration(hours: 6));
  }

  List<String> _extractTaskTitles(String raw) {
    final pieces = raw
        .split(RegExp(r'[\n;,]+'))
        .map((entry) => entry.trim())
        .where((entry) => entry.isNotEmpty)
        .toList(growable: false);
    if (pieces.isEmpty) {
      return const <String>['Untitled Task'];
    }
    return pieces;
  }

  int _estimateTotalSeconds({
    required int taskCount,
    required int defaultWorkSeconds,
  }) {
    final count = taskCount <= 0 ? 1 : taskCount;
    return count * max(60, defaultWorkSeconds);
  }

  List<String> _buildMockDraftTitles(List<String> requested) {
    if (requested.length >= 3) {
      return requested.take(8).toList(growable: false);
    }
    if (requested.isEmpty) {
      return const <String>[
        'Plan today priorities',
        'Focused execution block',
        'Admin follow-up',
        'Review and next steps',
      ];
    }
    if (requested.length == 1) {
      final base = requested.first;
      return <String>[
        'Plan scope for $base',
        'Focused execution for $base',
        'Admin follow-up for $base',
        'Review and next steps for $base',
      ];
    }
    return <String>[
      requested[0],
      requested[1],
      'Admin follow-up for ${requested[0]}',
      'Review and next steps for ${requested[1]}',
    ];
  }

  String _mockDescriptionFor({
    required String stepTitle,
    required String contextText,
  }) {
    final shortContext = contextText.trim();
    if (shortContext.isEmpty) {
      return 'AI draft task. You can edit title, time, category, and deadline before apply.';
    }
    return 'AI draft task based on your context: $shortContext';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Plan with AI',
      currentRoute: AppRoutes.aiPlanner,
      popToRootOnBack: false,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return Align(
                    alignment: msg.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(
                        color: msg.isUser
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(msg.text),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _composerController,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: const InputDecoration(
                        hintText: 'Type your message...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _sendMessage(),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_isGenerating || !_isReadyToSubmit)
                      ? null
                      : _generatePlan,
                  icon: _isGenerating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: const Text('Suggest Plan'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    return '${h.toString().padLeft(2, '0')}h '
        '${m.toString().padLeft(2, '0')}m '
        '${s.toString().padLeft(2, '0')}s';
  }
}

class _ChatMessage {
  const _ChatMessage._({required this.isUser, required this.text});

  const _ChatMessage.user(String text) : this._(isUser: true, text: text);
  const _ChatMessage.ai(String text) : this._(isUser: false, text: text);

  final bool isUser;
  final String text;
}
