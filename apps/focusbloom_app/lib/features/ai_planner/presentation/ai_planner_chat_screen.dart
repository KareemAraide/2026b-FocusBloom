import 'dart:async';

import 'package:flutter/material.dart';

import '../data/ai_plan_service.dart';
import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/app_connectivity_store.dart';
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

  String _tasksAnswer = '';
  String _deadlineAnswer = '';
  String _overridesAnswer = '';
  String _additionalContextAnswer = '';

  bool _isGenerating = false;
  bool _isAssessing = false;
  bool _readyDialogOpen = false;

  bool get _isReadyToSubmit => _tasksAnswer.trim().isNotEmpty;
  bool get _isBusy => _isAssessing || _isGenerating;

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
      const _ChatMessage.ai(
        'Hi! I can help you build and discuss a task plan.',
      ),
    );
    _messages.add(
      const _ChatMessage.ai(
        'Tell me what you want to plan, and include anything you already know: '
        'deadline, start time, available days, preferred work hours, '
        'session length, break length, and category.',
      ),
    );
    _messages.add(
      const _ChatMessage.ai(
        'You can talk through the plan with me first, change details, '
        'or add constraints as we go. I can draft up to 10 tasks.',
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

  Future<void> _sendMessage([String? quickValue]) async {
    if (_isAssessing || _isGenerating) return;
    final text = (quickValue ?? _composerController.text).trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(_ChatMessage.user(text));
      _composerController.clear();
    });

    _scrollChatToBottom();
    await _assessConversation();
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _assessConversation() async {
    if (AppConnectivityStore.instance.isOffline) {
      _showMessage(
        'Plan with AI requires an internet connection.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isAssessing = true;
    });

    try {
      await CategoryService.instance.ensureDefaultCategory();
      final existingCategories = await CategoryService.instance
          .watchCategories()
          .first;
      final settings = AppSettingsStore.instance.settings;
      final decision = await AiPlanService.instance.assessChat(
        messages: _messages
            .map(
              (message) => AiPlanChatMessage(
                role: message.isUser ? 'user' : 'assistant',
                text: message.text,
              ),
            )
            .toList(growable: false),
        settings: settings,
        existingCategories: existingCategories,
      );

      if (!mounted) return;
      final conversationNotes = _userConversationNotes();
      setState(() {
        _tasksAnswer = decision.tasksInput;
        _deadlineAnswer = decision.deadlineAnswer;
        _overridesAnswer = decision.overridesAnswer;
        _additionalContextAnswer = _mergeContext(
          decision.additionalContext,
          conversationNotes,
        );
        if (!decision.hasEnoughInformation &&
            decision.assistantMessage.isNotEmpty) {
          _messages.add(_ChatMessage.ai(decision.assistantMessage));
        }
      });
      _scrollChatToBottom();

      if (decision.hasEnoughInformation) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_showReadyToPlanDialog());
        });
      }
    } on AiPlanGenerationException catch (error) {
      if (!mounted) return;
      _showMessage(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        'AI planning is temporarily unavailable. Try again in a moment.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAssessing = false;
        });
      }
    }
  }

  String _userConversationNotes() {
    return _messages
        .where((message) => message.isUser)
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty)
        .join('\n');
  }

  String _mergeContext(String primary, String fallback) {
    final parts = <String>[
      if (primary.trim().isNotEmpty) primary.trim(),
      if (fallback.trim().isNotEmpty) 'Full user notes:\n${fallback.trim()}',
    ];
    return parts.join('\n\n');
  }

  Future<void> _showReadyToPlanDialog() async {
    if (_isGenerating || !_isReadyToSubmit || _readyDialogOpen) return;
    _readyDialogOpen = true;
    final action = await showDialog<_ReadyPlanAction>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Ready to make the plan?'),
          content: const Text(
            'I can create the draft tasks now, or you can add more details first.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_ReadyPlanAction.addMore),
              child: const Text('Add more info'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_ReadyPlanAction.makePlan),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Make plan'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    _readyDialogOpen = false;
    switch (action) {
      case _ReadyPlanAction.makePlan:
        await _generatePlan();
      case _ReadyPlanAction.addMore:
        setState(() {
          _messages.add(
            const _ChatMessage.ai(
              'Sure. Add anything else I should consider, and I will decide when to ask again.',
            ),
          );
        });
        _scrollChatToBottom();
      case null:
        break;
    }
  }

  Future<void> _generatePlan() async {
    if (AppConnectivityStore.instance.isOffline) {
      _showMessage(
        'Plan with AI requires an internet connection.',
        isError: true,
      );
      return;
    }
    if (!_isReadyToSubmit) {
      _showMessage('Describe what you want to plan first.', isError: true);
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

      final plan = await AiPlanService.instance.generatePlan(
        tasksInput: _tasksAnswer,
        deadlineAnswer: _deadlineAnswer,
        overridesAnswer: _overridesAnswer,
        additionalContext: _additionalContextAnswer,
        existingCategories: existingCategories,
        settings: settings,
      );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AiPlanDraftScreen(
            goal: _tasksAnswer,
            planNote: plan.planNote,
            initialDraft: plan.tasks,
          ),
        ),
      );
    } on AiPlanGenerationException catch (error) {
      if (!mounted) return;
      _showMessage(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        'AI planning is temporarily unavailable. Try again in a moment.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _openManualTask() async {
    final draft = await showTaskEditorScreen(
      context: context,
      initialStartAt: DateTime.now(),
    );
    if (draft == null) return;
    try {
      await TaskService.instance.createTask(draft);
      if (!mounted) return;
      _showMessage('Task created.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not create task.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Plan with AI',
      currentRoute: AppRoutes.aiPlanner,
      popToRootOnBack: false,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: AppConnectivityStore.instance,
          builder: (context, _) {
            if (AppConnectivityStore.instance.isOffline) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const OfflineNotice(
                    title: 'Plan with AI unavailable',
                    message:
                        'AI planning needs an internet connection. You can still create tasks manually while offline.',
                    icon: Icons.auto_awesome_outlined,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _openManualTask,
                    icon: const Icon(Icons.add_task_outlined),
                    label: const Text('Create Task Manually'),
                  ),
                ],
              );
            }

            return Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    itemCount: _messages.length + (_isBusy ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= _messages.length) {
                        return _TypingBubble(
                          text: _isGenerating
                              ? 'Creating your draft plan...'
                              : 'Reading your details...',
                        );
                      }
                      final msg = _messages[index];
                      return _ChatBubble(message: msg);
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
                          enabled: !_isBusy,
                          onSubmitted: (_) => unawaited(_sendMessage()),
                          decoration: const InputDecoration(
                            hintText: 'Type your message...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _isBusy
                            ? null
                            : () => unawaited(_sendMessage()),
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
                if (_isBusy)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: LinearProgressIndicator(),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _ReadyPlanAction { addMore, makePlan }

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final _ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: message.isUser
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(message.isUser ? 16 : 4),
            bottomRight: Radius.circular(message.isUser ? 4 : 16),
          ),
          border: Border.all(
            color: message.isUser
                ? theme.colorScheme.primary.withValues(alpha: 0.20)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Text(message.text),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage._({required this.isUser, required this.text});

  const _ChatMessage.user(String text) : this._(isUser: true, text: text);
  const _ChatMessage.ai(String text) : this._(isUser: false, text: text);

  final bool isUser;
  final String text;
}
