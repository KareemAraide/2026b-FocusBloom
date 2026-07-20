import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/grouped_task_list_view.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
import '../../calendar/presentation/day_task_list_screen.dart';
import '../models/ai_plan_draft_item.dart';

class AiPlanDraftScreen extends StatefulWidget {
  const AiPlanDraftScreen({
    required this.goal,
    required this.planNote,
    required this.initialDraft,
    super.key,
  });

  final String goal;
  final String planNote;
  final List<AiPlanDraftItem> initialDraft;

  @override
  State<AiPlanDraftScreen> createState() => _AiPlanDraftScreenState();
}

class _AiPlanDraftScreenState extends State<AiPlanDraftScreen> {
  late List<AiPlanDraftItem> _items;
  bool _isCommitting = false;

  @override
  void initState() {
    super.initState();
    _items = List<AiPlanDraftItem>.from(widget.initialDraft);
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

  Future<void> _editItem(AiPlanDraftItem item) async {
    final draft = await showTaskEditorScreen(
      context: context,
      initialStartAt: item.startAt,
      initialDraft: item.toTaskDraft(),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _items = _items
          .map(
            (entry) => entry.id == item.id
                ? AiPlanDraftItem.fromTaskDraft(id: entry.id, draft: draft)
                : entry,
          )
          .toList(growable: false);
    });
  }

  Future<void> _addItem() async {
    final now = DateTime.now();
    final draft = await showTaskEditorScreen(
      context: context,
      initialStartAt: now,
    );
    if (draft == null || !mounted) return;

    setState(() {
      _items = <AiPlanDraftItem>[
        ..._items,
        AiPlanDraftItem.fromTaskDraft(
          id: 'draft_${DateTime.now().microsecondsSinceEpoch}',
          draft: draft,
        ),
      ];
    });
  }

  void _deleteItem(AiPlanDraftItem item) {
    setState(() {
      _items = _items
          .where((entry) => entry.id != item.id)
          .toList(growable: false);
    });
  }

  AiPlanDraftItem? _findDraftById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> _openDraftTaskActions(
    BuildContext rowContext,
    FocusTask task,
  ) async {
    final item = _findDraftById(task.id);
    if (item == null) return;

    final renderBox = rowContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(rowContext).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) return;

    final rowTopRight = renderBox.localToGlobal(
      Offset(renderBox.size.width, 0),
      ancestor: overlay,
    );
    final anchor = Rect.fromLTWH(
      rowTopRight.dx - 48,
      rowTopRight.dy + 12,
      40,
      renderBox.size.height - 24,
    );

    final action = await showMenu<_DraftTaskAction>(
      context: rowContext,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      items: const [
        PopupMenuItem<_DraftTaskAction>(
          value: _DraftTaskAction.edit,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit'),
          ),
        ),
        PopupMenuItem<_DraftTaskAction>(
          value: _DraftTaskAction.delete,
          child: ListTile(
            dense: true,
            leading: Icon(Icons.delete_outline),
            title: Text('Delete'),
          ),
        ),
      ],
    );

    if (action == null || !mounted) return;
    final latestItem = _findDraftById(item.id);
    if (latestItem == null) return;

    switch (action) {
      case _DraftTaskAction.edit:
        await _editItem(latestItem);
        return;
      case _DraftTaskAction.delete:
        _deleteItem(latestItem);
        return;
    }
  }

  FocusTask _toDraftTask(AiPlanDraftItem item) {
    return FocusTask(
      id: item.id,
      title: item.title,
      description: item.description,
      startAt: item.startAt,
      endAt: item.endAt,
      workTimeSeconds: item.workTimeSeconds,
      categoryId: item.categoryId,
      focusModeDefaultEnabled: item.focusModeDefaultEnabled,
      deadlineAt: item.deadlineAt,
      completed: false,
    );
  }

  Future<void> _commitPlan() async {
    if (_items.isEmpty) {
      _showMessage('Add at least one task before apply.', isError: true);
      return;
    }

    setState(() {
      _isCommitting = true;
    });

    try {
      final ordered = List<AiPlanDraftItem>.from(_items)
        ..sort((a, b) => a.startAt.compareTo(b.startAt));

      for (final entry in ordered) {
        await TaskService.instance.createTask(entry.toTaskDraft());
      }

      await HistoryService.instance.logEvent(
        category: HistoryEventCategory.tasks,
        type: 'ai_plan_applied',
        title: 'AI plan applied',
        description:
            'Goal: ${widget.goal.trim()} • Tasks added: ${ordered.length}',
        data: <String, dynamic>{
          'goal': widget.goal.trim(),
          'taskCount': ordered.length,
        },
      );

      if (!mounted) return;
      _showMessage('Plan applied. Tasks added to your account.');

      final firstDay = DateTime(
        ordered.first.startAt.year,
        ordered.first.startAt.month,
        ordered.first.startAt.day,
      );

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => DayTaskListScreen(selectedDate: firstDay),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not apply AI plan.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isCommitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'AI Draft Tasks',
      currentRoute: '${AppRoutes.home}/ai-draft',
      popToRootOnBack: false,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DraftPlanHeader(
                goal: widget.goal,
                planNote: widget.planNote,
                taskCount: _items.length,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: StreamBuilder<List<TaskCategory>>(
                  stream: CategoryService.instance.watchCategories(),
                  builder: (context, snapshot) {
                    final categories = snapshot.data ?? const <TaskCategory>[];
                    final categoriesById = {
                      for (final category in categories) category.id: category,
                    };

                    if (_items.isEmpty) {
                      return Center(
                        child: Text(
                          'Draft is empty. Add tasks to continue.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      );
                    }

                    final draftTasks = _items
                        .map(_toDraftTask)
                        .toList(growable: false);
                    return GroupedTaskListView(
                      tasks: draftTasks,
                      categoriesById: categoriesById,
                      filter: const TaskListFilter(
                        completion: CompletionFilter.uncompleted,
                      ),
                      emptyMessage: 'Draft is empty. Add tasks to continue.',
                      onTaskTap: (rowContext, task) async {
                        await _openDraftTaskActions(rowContext, task);
                      },
                      onToggleComplete: (_, value) {
                        _showMessage(
                          'Draft tasks cannot be completed here. Edit or apply the plan.',
                          isError: true,
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isCommitting ? null : _addItem,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Task'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isCommitting ? null : _commitPlan,
                      icon: _isCommitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline),
                      label: const Text('Apply Plan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _DraftTaskAction { edit, delete }

class _DraftPlanHeader extends StatelessWidget {
  const _DraftPlanHeader({
    required this.goal,
    required this.planNote,
    required this.taskCount,
  });

  final String goal;
  final String planNote;
  final int taskCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cleanedGoal = goal.trim().replaceAll(RegExp(r'\s+'), ' ');
    final shownGoal = cleanedGoal.length > 96
        ? '${cleanedGoal.substring(0, 93)}...'
        : cleanedGoal;
    final shownNote = planNote.trim().isEmpty
        ? 'Review the draft before applying it to your tasks.'
        : planNote.trim();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.auto_awesome,
                color: colors.onPrimaryContainer,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Draft ready',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    shownNote,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _DraftMetaChip(
                        icon: Icons.checklist_rtl,
                        label: '$taskCount task${taskCount == 1 ? '' : 's'}',
                      ),
                      if (shownGoal.isNotEmpty)
                        _DraftMetaChip(
                          icon: Icons.flag_outlined,
                          label: shownGoal,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DraftMetaChip extends StatelessWidget {
  const _DraftMetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
