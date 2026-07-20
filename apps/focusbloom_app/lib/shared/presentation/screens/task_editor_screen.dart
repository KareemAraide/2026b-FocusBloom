import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../features/friends/data/friends_service.dart';
import '../../../features/friends/models/friend_models.dart';
import '../../../features/friends/presentation/friend_avatar.dart';
import '../../data/category_service.dart';
import '../../models/focus_task.dart';
import '../../models/task_category.dart';
import '../../state/app_settings_store.dart';
import '../../state/focus_mode_store.dart';

const _editorLightBackground = Color(0xFFF6F5F8);
const _maxWorkDurationSeconds = (23 * 3600) + (59 * 60) + 59;

Future<TaskDraft?> showTaskEditorScreen({
  required BuildContext context,
  required DateTime initialStartAt,
  TaskDraft? initialDraft,
  bool allowFriendSharing = false,
  bool canEdit = true,
  bool canResendSharedPartners = false,
  VoidCallback? onStartFocus,
  Future<bool> Function()? onDelete,
  Future<bool> Function(TaskDraft draft)? onSave,
}) {
  final isEditing = initialDraft != null;
  return Navigator.of(context).push<TaskDraft>(
    MaterialPageRoute<TaskDraft>(
      builder: (context) {
        return _TaskEditorScreen(
          initialStartAt: initialStartAt,
          initialDraft: initialDraft,
          allowFriendSharing: allowFriendSharing,
          canEdit: canEdit,
          canResendSharedPartners: canResendSharedPartners,
          onStartFocus: onStartFocus,
          screenTitle: isEditing ? 'Task details' : 'New task',
          submitLabel: isEditing ? 'Save' : 'Create Task',
          onDelete: onDelete,
          onSave: onSave,
          introText: isEditing
              ? 'Review this task before making changes.'
              : 'Set the title, schedule, and focus time before adding it.',
        );
      },
    ),
  );
}

class _TaskEditorScreen extends StatefulWidget {
  const _TaskEditorScreen({
    required this.initialStartAt,
    this.initialDraft,
    this.allowFriendSharing = false,
    this.canEdit = true,
    this.canResendSharedPartners = false,
    this.onStartFocus,
    this.screenTitle = 'Task',
    this.submitLabel = 'Save',
    this.onDelete,
    this.onSave,
    this.introText = 'Make the task clear, scheduled, and ready to focus.',
  });

  final DateTime initialStartAt;
  final TaskDraft? initialDraft;
  final bool allowFriendSharing;
  final bool canEdit;
  final bool canResendSharedPartners;
  final VoidCallback? onStartFocus;
  final String screenTitle;
  final String submitLabel;
  final Future<bool> Function()? onDelete;
  final Future<bool> Function(TaskDraft draft)? onSave;
  final String introText;

  @override
  State<_TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<_TaskEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;
  late final TextEditingController _friendSearchController;

  late DateTime _startAt;
  late DateTime _endAt;
  DateTime? _deadlineAt;
  bool _focusModeEnabledForEditor = false;
  bool _isLoadingCategories = true;
  bool _isLoadingFriends = false;
  bool _allowSharedFriendEditing = false;
  List<TaskCategory> _categories = const <TaskCategory>[];
  List<FriendListItem> _friends = const <FriendListItem>[];
  final Set<String> _selectedFriendUids = <String>{};
  final Set<String> _pendingSharedFriendUids = <String>{};
  final Set<String> _stagedResendFriendUids = <String>{};
  final Set<String> _stagedRemoveFriendUids = <String>{};
  final Map<String, TaskDraftSharedPartner> _sharedPartnerSummaries =
      <String, TaskDraftSharedPartner>{};
  String? _selectedCategoryId;
  StreamSubscription<List<TaskCategory>>? _categoriesSubscription;
  StreamSubscription<List<FriendListItem>>? _friendsSubscription;
  late TaskDraft? _savedDraft;
  late bool _isEditMode;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final baseDraft = widget.initialDraft;
    _savedDraft = baseDraft;
    _isEditMode =
        baseDraft == null || (widget.canEdit && widget.onSave == null);
    _startAt = baseDraft?.startAt ?? widget.initialStartAt;
    _deadlineAt = baseDraft?.deadlineAt;

    _titleController = TextEditingController(text: baseDraft?.title ?? '');
    _descriptionController = TextEditingController(
      text: baseDraft?.description ?? '',
    );

    final defaultSeconds =
        AppSettingsStore.instance.settings.defaultTaskWorkTimeSeconds;
    final initialDuration = Duration(
      seconds: baseDraft?.workTimeSeconds ?? defaultSeconds,
    );
    _hoursController = TextEditingController();
    _minutesController = TextEditingController();
    _secondsController = TextEditingController();
    _friendSearchController = TextEditingController();
    _allowSharedFriendEditing = baseDraft?.sharedSessionInviteeCanEdit ?? false;
    _selectedFriendUids.addAll(baseDraft?.sharedFriendUids ?? const <String>[]);
    _pendingSharedFriendUids.addAll(
      baseDraft?.pendingSharedFriendUids ?? const <String>[],
    );
    _stagedResendFriendUids.addAll(
      (baseDraft?.sharedPartners ?? const <TaskDraftSharedPartner>[])
          .where((partner) => partner.status == 'willResend')
          .map((partner) => partner.uid),
    );
    _stagedRemoveFriendUids.addAll(
      (baseDraft?.sharedPartners ?? const <TaskDraftSharedPartner>[])
          .where((partner) => partner.status == 'willRemove')
          .map((partner) => partner.uid),
    );
    for (final partner
        in baseDraft?.sharedPartners ?? const <TaskDraftSharedPartner>[]) {
      _sharedPartnerSummaries[partner.uid] = partner;
    }
    _setWorkFromDuration(initialDuration);

    _endAt = _startAt.add(_readWorkDuration());
    _selectedCategoryId = baseDraft?.categoryId;
    _bindCategories();
    if (widget.allowFriendSharing) {
      _bindFriends();
    }
  }

  void _applyDraftToFields(TaskDraft draft) {
    _titleController.text = draft.title;
    _descriptionController.text = draft.description;
    _startAt = draft.startAt;
    _endAt = draft.endAt;
    _deadlineAt = draft.deadlineAt;
    _selectedCategoryId = draft.categoryId;
    _selectedFriendUids
      ..clear()
      ..addAll(draft.sharedFriendUids);
    _pendingSharedFriendUids
      ..clear()
      ..addAll(draft.pendingSharedFriendUids);
    _stagedResendFriendUids
      ..clear()
      ..addAll(
        draft.sharedPartners
            .where((partner) => partner.status == 'willResend')
            .map((partner) => partner.uid),
      );
    _stagedRemoveFriendUids
      ..clear()
      ..addAll(
        draft.sharedPartners
            .where((partner) => partner.status == 'willRemove')
            .map((partner) => partner.uid),
      );
    _sharedPartnerSummaries
      ..clear()
      ..addEntries(
        draft.sharedPartners.map((partner) => MapEntry(partner.uid, partner)),
      );
    _allowSharedFriendEditing = draft.sharedSessionInviteeCanEdit;
    _setWorkFromDuration(Duration(seconds: draft.workTimeSeconds));
  }

  void _enterEditMode() {
    setState(() {
      _isEditMode = true;
    });
  }

  void _cancelEditMode() {
    final draft = _savedDraft;
    if (draft == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _applyDraftToFields(draft);
      _isEditMode = false;
    });
  }

  @override
  void dispose() {
    _categoriesSubscription?.cancel();
    _friendsSubscription?.cancel();
    _titleController.dispose();
    _descriptionController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    _friendSearchController.dispose();
    super.dispose();
  }

  void _bindFriends() {
    _isLoadingFriends = true;
    _friendsSubscription = FriendsService.instance.watchFriends().listen(
      (friends) {
        if (!mounted) return;
        setState(() {
          _friends = friends;
          _isLoadingFriends = false;
          _selectedFriendUids.removeWhere(
            (uid) =>
                !friends.any((friend) => friend.uid == uid) &&
                !_sharedPartnerSummaries.containsKey(uid),
          );
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _friends = const <FriendListItem>[];
          _isLoadingFriends = false;
        });
      },
    );
  }

  Future<void> _bindCategories() async {
    try {
      await CategoryService.instance.ensureDefaultCategory();
      _categoriesSubscription = CategoryService.instance
          .watchCategories()
          .listen((categories) {
            if (!mounted) return;
            setState(() {
              _categories = categories;
              _isLoadingCategories = false;
              _selectedCategoryId = _resolveSelectedCategoryId(
                selectedId: _selectedCategoryId,
                categories: categories,
              );
            });
          });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingCategories = false;
      });
    }
  }

  String _resolveSelectedCategoryId({
    required String? selectedId,
    required List<TaskCategory> categories,
  }) {
    final current = selectedId?.trim();
    if (current != null && current.isNotEmpty) {
      final exists = categories.any((category) => category.id == current);
      if (exists) return current;
    }
    final defaultExists = categories.any(
      (category) => category.id == kDefaultCategoryId,
    );
    if (defaultExists) return kDefaultCategoryId;
    if (categories.isNotEmpty) return categories.first.id;
    return kDefaultCategoryId;
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _formatTime24(DateTime date) {
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  bool _isDeadlineOverdue() {
    final deadline = _deadlineAt;
    if (deadline == null) return false;
    return deadline.isBefore(DateTime.now());
  }

  void _setWorkFromDuration(Duration duration) {
    final totalSeconds = duration.inSeconds
        .clamp(0, _maxWorkDurationSeconds)
        .toInt();
    final hours = (totalSeconds ~/ 3600).clamp(0, 23);
    final minutes = ((totalSeconds % 3600) ~/ 60).clamp(0, 59);
    final seconds = (totalSeconds % 60).clamp(0, 59);

    _hoursController.text = hours.toString().padLeft(2, '0');
    _minutesController.text = minutes.toString().padLeft(2, '0');
    _secondsController.text = seconds.toString().padLeft(2, '0');
  }

  int _readPart(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value ?? 0;
  }

  Duration _readWorkDuration() {
    final hours = _readPart(_hoursController).clamp(0, 23);
    final minutes = _readPart(_minutesController).clamp(0, 59);
    final seconds = _readPart(_secondsController).clamp(0, 59);
    final totalSeconds = (hours * 3600) + (minutes * 60) + seconds;
    return totalSeconds <= 0
        ? const Duration(minutes: 30)
        : Duration(seconds: totalSeconds);
  }

  void _onWorkPartsChanged() {
    setState(() {
      _endAt = _startAt.add(_readWorkDuration());
    });
  }

  void _onWorkPartChanged(TextEditingController controller, int maxValue) {
    final text = controller.text.trim();
    final value = int.tryParse(text);
    if (value != null && value > maxValue) {
      final next = maxValue.toString().padLeft(2, '0');
      controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
    _onWorkPartsChanged();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startAt,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;

    setState(() {
      final duration = _readWorkDuration();
      _startAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _startAt.hour,
        _startAt.minute,
      );
      _endAt = _startAt.add(duration);
    });
  }

  Future<TimeOfDay?> _show24hPicker(TimeOfDay initial) {
    return showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
  }

  Future<void> _pickStartTime() async {
    final picked = await _show24hPicker(
      TimeOfDay(hour: _startAt.hour, minute: _startAt.minute),
    );
    if (picked == null) return;

    setState(() {
      final duration = _readWorkDuration();
      _startAt = DateTime(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        picked.hour,
        picked.minute,
      );
      _endAt = _startAt.add(duration);
    });
  }

  Future<void> _pickEndTime() async {
    final picked = await _show24hPicker(
      TimeOfDay(hour: _endAt.hour, minute: _endAt.minute),
    );
    if (picked == null) return;

    setState(() {
      _endAt = DateTime(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        picked.hour,
        picked.minute,
      );
      if (!_endAt.isAfter(_startAt)) {
        _endAt = _endAt.add(const Duration(days: 1));
      }
      _setWorkFromDuration(_endAt.difference(_startAt));
      _endAt = _startAt.add(_readWorkDuration());
    });
  }

  Future<void> _pickDeadlineDate() async {
    final now = DateTime.now();
    final base = _deadlineAt ?? _startAt;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null) return;

    setState(() {
      _deadlineAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        base.hour,
        base.minute,
      );
    });
  }

  Future<void> _pickDeadlineTime() async {
    final base = _deadlineAt ?? _startAt;
    final pickedTime = await _show24hPicker(
      TimeOfDay(hour: base.hour, minute: base.minute),
    );
    if (pickedTime == null) return;

    setState(() {
      _deadlineAt = DateTime(
        base.year,
        base.month,
        base.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _createCategoryFlow() async {
    final controller = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Create Category'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Category name',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    final name = createdName?.trim() ?? '';
    if (name.isEmpty) return;

    try {
      final category = await CategoryService.instance.createCategory(name);
      if (!mounted) return;
      setState(() {
        _selectedCategoryId = category.id;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create category.')),
      );
    }
  }

  Future<void> _renameCategory(TaskCategory category) async {
    final controller = TextEditingController(text: category.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Rename Category'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Category name',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    final name = newName?.trim() ?? '';
    if (name.isEmpty) return;

    try {
      await CategoryService.instance.renameCategory(
        categoryId: category.id,
        rawName: name,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not rename category.')),
      );
    }
  }

  Future<void> _deleteCategory(
    TaskCategory category,
    List<TaskCategory> currentCategories,
  ) async {
    if (currentCategories.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least one category is required.')),
      );
      return;
    }

    final candidateTargets = currentCategories
        .where((item) => item.id != category.id)
        .toList(growable: false);
    if (candidateTargets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No target category available.')),
      );
      return;
    }

    bool deleteTasksInCategory = false;
    String migrateToCategoryId = candidateTargets.first.id;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Delete Category'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Delete "${category.name}" tasks handling:'),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Migrate tasks'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Delete tasks'),
                      ),
                    ],
                    selected: {deleteTasksInCategory},
                    onSelectionChanged: (selected) {
                      setDialogState(() {
                        deleteTasksInCategory = selected.first;
                      });
                    },
                  ),
                  if (!deleteTasksInCategory)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: DropdownButtonFormField<String>(
                        initialValue: migrateToCategoryId,
                        decoration: const InputDecoration(
                          labelText: 'Target category',
                          border: OutlineInputBorder(),
                        ),
                        items: candidateTargets
                            .map(
                              (target) => DropdownMenuItem<String>(
                                value: target.id,
                                child: Text(target.name),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() {
                            migrateToCategoryId = value;
                          });
                        },
                      ),
                    ),
                  if (!deleteTasksInCategory)
                    const Text(
                      'Tasks will move to selected category before deletion.',
                    )
                  else
                    const Text('All tasks in this category will be deleted.'),
                  const SizedBox(height: 8),
                  Text(
                    'This action deletes the category.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.red),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Delete'),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed != true) return;

    try {
      await CategoryService.instance.deleteCategoryWithAction(
        categoryId: category.id,
        deleteTasksInCategory: deleteTasksInCategory,
        migrateToCategoryId: deleteTasksInCategory ? null : migrateToCategoryId,
      );
      if (!mounted) return;
      if (_selectedCategoryId == category.id) {
        setState(() {
          _selectedCategoryId = kDefaultCategoryId;
        });
      }
    } catch (error) {
      if (!mounted) return;
      final text = error is StateError
          ? error.message
          : 'Could not delete category.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _openManageCategories() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return StreamBuilder<List<TaskCategory>>(
          stream: CategoryService.instance.watchCategories(),
          builder: (context, snapshot) {
            final modalCategories = snapshot.data ?? const <TaskCategory>[];
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manage Categories',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (modalCategories.isEmpty)
                      const ListTile(dense: true, title: Text('No categories'))
                    else
                      SizedBox(
                        height: 280,
                        child: ListView.builder(
                          itemCount: modalCategories.length,
                          itemBuilder: (context, index) {
                            final category = modalCategories[index];
                            final canDelete = modalCategories.length > 1;
                            return ListTile(
                              title: Text(category.name),
                              subtitle: category.isDefault
                                  ? const Text('Default')
                                  : null,
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    tooltip: 'Rename',
                                    onPressed: () => _renameCategory(category),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: canDelete
                                        ? 'Delete'
                                        : 'At least one category is required',
                                    onPressed: canDelete
                                        ? () => _deleteCategory(
                                            category,
                                            modalCategories,
                                          )
                                        : null,
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: _createCategoryFlow,
                        icon: const Icon(Icons.add),
                        label: const Text('Create Category'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openBlockedAppsDrawer() async {
    final store = FocusModeStore.instance;
    await store.refreshDeviceState();
    await store.refreshAvailableApps();
    if (!mounted) return;

    final selected = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        final theme = Theme.of(sheetContext);
        final searchController = TextEditingController();
        var query = '';
        var selectedApps = store.blockedApps;

        return StatefulBuilder(
          builder: (context, setSheetState) {
            final normalizedQuery = query.trim().toLowerCase();
            final filteredApps = normalizedQuery.isEmpty
                ? store.availableApps
                : store.availableApps
                      .where(
                        (app) =>
                            app.label.toLowerCase().contains(normalizedQuery),
                      )
                      .toList(growable: false);
            final canEdit = store.hasAppBlockingPermission;
            final selectedVisibleCount = filteredApps
                .where((app) => selectedApps.contains(app.id))
                .length;

            void selectVisible() {
              setSheetState(() {
                selectedApps = <String>{
                  ...selectedApps,
                  ...filteredApps.map((app) => app.id),
                };
              });
            }

            void clearVisible() {
              final visibleIds = filteredApps.map((app) => app.id).toSet();
              setSheetState(() {
                selectedApps = selectedApps
                    .where((id) => !visibleIds.contains(id))
                    .toSet();
              });
            }

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.86,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    4,
                    20,
                    16 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Blocked Apps',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${selectedApps.length} selected',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      if (!canEdit) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer.withValues(
                              alpha: 0.42,
                            ),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                color: colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Grant app blocking permission to select apps.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onErrorContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await store
                                      .openAppBlockingPermissionSettings();
                                  await store.refreshDeviceState(
                                    includeAvailableApps: true,
                                  );
                                  setSheetState(() {});
                                },
                                child: const Text('Open'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextField(
                        autofocus: true,
                        controller: searchController,
                        decoration: InputDecoration(
                          hintText: 'Search apps',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    searchController.clear();
                                    setSheetState(() {
                                      query = '';
                                    });
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                ),
                          filled: true,
                          fillColor: colorScheme.surfaceContainerLowest,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (value) {
                          setSheetState(() {
                            query = value;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: canEdit && filteredApps.isNotEmpty
                                  ? selectVisible
                                  : null,
                              child: const Text('Select shown'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  canEdit &&
                                      filteredApps.isNotEmpty &&
                                      selectedVisibleCount > 0
                                  ? clearVisible
                                  : null,
                              child: const Text('Clear shown'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: store.availableApps.isEmpty
                            ? const Center(
                                child: Text('No launchable apps found.'),
                              )
                            : filteredApps.isEmpty
                            ? const Center(
                                child: Text('No apps match your search.'),
                              )
                            : ListView.separated(
                                itemCount: filteredApps.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) {
                                  final app = filteredApps[index];
                                  final selected = selectedApps.contains(
                                    app.id,
                                  );
                                  return Material(
                                    color: selected
                                        ? colorScheme.primaryContainer
                                              .withValues(alpha: 0.55)
                                        : colorScheme.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(18),
                                    child: CheckboxListTile(
                                      enabled: canEdit,
                                      value: selected,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 3,
                                          ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      secondary: app.iconBytes == null
                                          ? Icon(
                                              Icons.apps_rounded,
                                              color: canEdit
                                                  ? colorScheme.onSurfaceVariant
                                                  : theme.disabledColor,
                                            )
                                          : Opacity(
                                              opacity: canEdit ? 1 : 0.38,
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                child: Image.memory(
                                                  app.iconBytes!,
                                                  width: 30,
                                                  height: 30,
                                                  fit: BoxFit.cover,
                                                  filterQuality:
                                                      FilterQuality.medium,
                                                ),
                                              ),
                                            ),
                                      title: Text(
                                        app.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onChanged: canEdit
                                          ? (value) {
                                              setSheetState(() {
                                                final next = <String>{
                                                  ...selectedApps,
                                                };
                                                if (value == true) {
                                                  next.add(app.id);
                                                } else {
                                                  next.remove(app.id);
                                                }
                                                selectedApps = next;
                                              });
                                            }
                                          : null,
                                    ),
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: canEdit
                            ? () => Navigator.of(context).pop(selectedApps)
                            : null,
                        child: const Text('Apply blocked apps'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (selected == null) return;
    store.setBlockedApps(selected);
    if (selected.isNotEmpty && !_focusModeEnabledForEditor) {
      setState(() {
        _focusModeEnabledForEditor = true;
      });
    }
  }

  String? _validateWorkParts() {
    final hours = int.tryParse(_hoursController.text.trim());
    final minutes = int.tryParse(_minutesController.text.trim());
    final seconds = int.tryParse(_secondsController.text.trim());

    if (hours == null || minutes == null || seconds == null) {
      return 'Work time must be numeric.';
    }
    if (hours < 0 || hours > 23) {
      return 'Hours must be 00-23.';
    }
    if (minutes < 0 || minutes > 59) {
      return 'Minutes must be 00-59.';
    }
    if (seconds < 0 || seconds > 59) {
      return 'Seconds must be 00-59.';
    }
    if ((hours * 3600) + (minutes * 60) + seconds <= 0) {
      return 'Work time must be greater than 00:00:00.';
    }
    return null;
  }

  TaskDraft? _buildValidatedDraft() {
    if (!(_formKey.currentState?.validate() ?? false)) return null;

    final workError = _validateWorkParts();
    if (workError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(workError)));
      return null;
    }

    final workDuration = _readWorkDuration();
    final workSeconds = workDuration.inSeconds;
    final resolvedEndAt = _startAt.add(workDuration);

    final activeSharedFriendUids = _selectedFriendUids
        .where((uid) => !_stagedRemoveFriendUids.contains(uid))
        .toList(growable: false);

    return TaskDraft(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      startAt: _startAt,
      endAt: resolvedEndAt,
      workTimeSeconds: workSeconds,
      categoryId: _selectedCategoryId ?? kDefaultCategoryId,
      deadlineAt: _deadlineAt,
      sharedFriendUids: activeSharedFriendUids,
      pendingSharedFriendUids: _pendingSharedFriendUids
          .where(activeSharedFriendUids.contains)
          .toList(growable: false),
      sharedPartners: _selectedSharedPartners(),
      sharedSessionInviteeCanEdit:
          activeSharedFriendUids.isNotEmpty && _allowSharedFriendEditing,
    );
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final draft = _buildValidatedDraft();
    if (draft == null) return;

    final onSave = widget.onSave;
    if (onSave == null || widget.initialDraft == null) {
      Navigator.of(context).pop(draft);
      return;
    }

    setState(() {
      _isSaving = true;
    });
    final saved = await onSave(draft);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (saved) {
        final savedDraft = _draftWithStagedResendsPending(draft);
        _savedDraft = savedDraft;
        _applyDraftToFields(savedDraft);
        _isEditMode = false;
      }
    });
  }

  TaskDraft _draftWithStagedResendsPending(TaskDraft draft) {
    return TaskDraft(
      title: draft.title,
      description: draft.description,
      startAt: draft.startAt,
      endAt: draft.endAt,
      workTimeSeconds: draft.workTimeSeconds,
      categoryId: draft.categoryId,
      deadlineAt: draft.deadlineAt,
      sharedFriendUids: draft.sharedFriendUids,
      pendingSharedFriendUids: draft.pendingSharedFriendUids,
      sharedPartners: draft.sharedPartners
          .map(
            (partner) => partner.status == 'willResend'
                ? TaskDraftSharedPartner(
                    uid: partner.uid,
                    email: partner.email,
                    displayName: partner.displayName,
                    status: 'pending',
                  )
                : partner.status == 'willRemove'
                ? TaskDraftSharedPartner(
                    uid: partner.uid,
                    email: partner.email,
                    displayName: partner.displayName,
                    status: 'removed',
                  )
                : partner,
          )
          .toList(growable: false),
      sharedSessionInviteeCanEdit: draft.sharedSessionInviteeCanEdit,
    );
  }

  Future<void> _confirmDelete() async {
    final onDelete = widget.onDelete;
    if (onDelete == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Delete task?'),
          content: const Text('This task will be removed from your schedule.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    final deleted = await onDelete();
    if (!mounted || !deleted) return;
    Navigator.of(context).pop();
  }

  Widget _timeBox({
    required TextEditingController controller,
    required String label,
    required bool compact,
    required int maxValue,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final radius = BorderRadius.circular(18);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: compact ? 54 : 58,
            child: TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style:
                  (compact
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.headlineSmall)
                      ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              decoration: InputDecoration(
                hintText: '00',
                counterText: '',
                filled: true,
                fillColor: colorScheme.surfaceContainerLowest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                errorStyle: const TextStyle(fontSize: 0, height: 0),
                border: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide(color: colorScheme.error, width: 1.2),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide(color: colorScheme.error, width: 1.2),
                ),
              ),
              onChanged: (_) => _onWorkPartChanged(controller, maxValue),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) return 'Required';
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _softFieldBorder({
    required BorderRadius borderRadius,
    BorderSide borderSide = BorderSide.none,
  }) {
    return OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: borderSide,
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    bool prominent = false,
    Color? fillColor,
    EdgeInsetsGeometry? contentPadding,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(prominent ? 22 : 18);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: fillColor ?? colorScheme.surfaceContainerLowest,
      contentPadding:
          contentPadding ??
          EdgeInsets.symmetric(
            horizontal: prominent ? 18 : 16,
            vertical: prominent ? 15 : 13,
          ),
      border: _softFieldBorder(borderRadius: radius),
      enabledBorder: _softFieldBorder(borderRadius: radius),
      focusedBorder: _softFieldBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: colorScheme.primary.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      errorBorder: _softFieldBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: colorScheme.error, width: 1.2),
      ),
      focusedErrorBorder: _softFieldBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: colorScheme.error, width: 1.2),
      ),
    );
  }

  InputDecoration _categoryDecoration() {
    final colorScheme = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(999));
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: colorScheme.surfaceContainerLowest,
      prefixIcon: Icon(
        Icons.folder_rounded,
        size: 18,
        color: colorScheme.onSurfaceVariant,
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 44),
      contentPadding: const EdgeInsets.fromLTRB(4, 10, 14, 10),
      border: _softFieldBorder(borderRadius: radius),
      enabledBorder: _softFieldBorder(borderRadius: radius),
      focusedBorder: _softFieldBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: colorScheme.primary.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
    );
  }

  Widget _softSelector({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onPressed,
    Color? tone,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final radius = BorderRadius.circular(20);
    final foreground = tone ?? colorScheme.onSurface;

    return _PressableSurface(
      color: colorScheme.surfaceContainerLowest,
      borderRadius: radius,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 18, color: tone ?? colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.12),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: Text(
                      key: ValueKey<String>('$label$value'),
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              Icons.chevron_right_rounded,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _scheduleTimeRange(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useRow = constraints.maxWidth >= 430;
        final startControl = _softSelector(
          icon: Icons.play_arrow_rounded,
          label: 'Start',
          value: _formatTime24(_startAt),
          onPressed: _pickStartTime,
        );
        final endControl = _softSelector(
          icon: Icons.stop_rounded,
          label: 'End',
          value: _formatTime24(_endAt),
          onPressed: _pickEndTime,
        );

        if (!useRow) {
          return Column(
            children: [startControl, const SizedBox(height: 10), endControl],
          );
        }

        return Row(
          children: [
            Expanded(child: startControl),
            const SizedBox(width: 10),
            Expanded(child: endControl),
          ],
        );
      },
    );
  }

  Widget _buildTimeSeparator({required bool compact}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 5 : 8, 27, compact ? 5 : 8, 0),
      child: Text(
        ':',
        style:
            (compact
                    ? Theme.of(context).textTheme.titleLarge
                    : Theme.of(context).textTheme.headlineSmall)
                ?.copyWith(fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _buildBasicsSection() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categoryDropdown = DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue:
          _categories.any((category) => category.id == _selectedCategoryId)
          ? _selectedCategoryId
          : null,
      decoration: _categoryDecoration(),
      items: [
        ..._categories.map(
          (category) => DropdownMenuItem<String>(
            value: category.id,
            child: Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const DropdownMenuItem<String>(
          value: '__create__',
          child: Text('+ Create category'),
        ),
      ],
      onChanged: (value) async {
        if (value == null) return;
        if (value == '__create__') {
          await _createCategoryFlow();
          return;
        }
        setState(() {
          _selectedCategoryId = value;
        });
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _titleController,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
          decoration: _fieldDecoration(
            label: 'Task name',
            hint: 'What are you focusing on?',
            prominent: true,
          ),
          textInputAction: TextInputAction.next,
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return 'Title is required';
            return null;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _descriptionController,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.35,
          ),
          decoration: _fieldDecoration(
            label: 'Description (optional)',
            hint: 'Optional details',
            fillColor: colorScheme.surfaceContainerLowest.withValues(
              alpha: 0.72,
            ),
          ),
          minLines: 2,
          maxLines: 4,
        ),
        const SizedBox(height: 14),
        if (_isLoadingCategories)
          const LinearProgressIndicator()
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Category',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Manage categories',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openManageCategories,
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              categoryDropdown,
            ],
          ),
      ],
    );
  }

  void _setDeadlineEnabled(bool enabled) {
    setState(() {
      _deadlineAt = enabled ? (_deadlineAt ?? _startAt) : null;
    });
  }

  Widget _buildDeadlineControl() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasDeadline = _deadlineAt != null;
    final isDeadlineOverdue = _isDeadlineOverdue();
    final deadline = _deadlineAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _setDeadlineEnabled(!hasDeadline),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Checkbox(
                    value: hasDeadline,
                    visualDensity: VisualDensity.compact,
                    onChanged: (value) => _setDeadlineEnabled(value ?? false),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Add deadline',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (deadline != null) ...[
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final useRow = constraints.maxWidth >= 430;
              final dateControl = _softSelector(
                icon: Icons.flag_rounded,
                label: 'Deadline date',
                value: _formatDate(deadline),
                tone: isDeadlineOverdue ? colorScheme.error : null,
                onPressed: _pickDeadlineDate,
              );
              final timeControl = _softSelector(
                icon: Icons.schedule_rounded,
                label: 'Deadline time',
                value: _formatTime24(deadline),
                tone: isDeadlineOverdue ? colorScheme.error : null,
                onPressed: _pickDeadlineTime,
              );

              if (!useRow) {
                return Column(
                  children: [
                    dateControl,
                    const SizedBox(height: 10),
                    timeControl,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: dateControl),
                  const SizedBox(width: 10),
                  Expanded(child: timeControl),
                ],
              );
            },
          ),
          if (isDeadlineOverdue) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: colorScheme.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'This deadline has already passed.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildScheduleSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _softSelector(
          icon: Icons.event_rounded,
          label: 'Date',
          value: _formatDate(_startAt),
          onPressed: _pickDate,
        ),
        const SizedBox(height: 10),
        _scheduleTimeRange(context),
        const SizedBox(height: 14),
        _buildDeadlineControl(),
      ],
    );
  }

  Widget _buildFocusTimeSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _timeBox(
                  controller: _hoursController,
                  label: 'HH',
                  compact: compact,
                  maxValue: 23,
                ),
                _buildTimeSeparator(compact: compact),
                _timeBox(
                  controller: _minutesController,
                  label: 'MM',
                  compact: compact,
                  maxValue: 59,
                ),
                _buildTimeSeparator(compact: compact),
                _timeBox(
                  controller: _secondsController,
                  label: 'SS',
                  compact: compact,
                  maxValue: 59,
                ),
              ],
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Text(
                key: ValueKey<DateTime>(_endAt),
                'Focus session ends at ${_formatTime24(_endAt)}.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 18),
            _buildFocusModeControl(),
          ],
        );
      },
    );
  }

  Widget _buildFocusModeControl() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: FocusModeStore.instance,
      builder: (context, _) {
        final store = FocusModeStore.instance;
        final enabled = _focusModeEnabledForEditor;
        final blockedLabel = enabled
            ? store.blockedCount == 1
                  ? '1 app blocked'
                  : '${store.blockedCount} apps blocked'
            : 'App blocking off';

        final cardColor = enabled
            ? colorScheme.primaryContainer.withValues(alpha: 0.34)
            : colorScheme.surfaceContainerLowest;
        return Material(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _openBlockedAppsDrawer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 20,
                        color: enabled
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Focus Mode',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              blockedLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: enabled,
                        onChanged: (value) {
                          setState(() {
                            _focusModeEnabledForEditor = value;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _openBlockedAppsDrawer,
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Search and choose apps'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _friendAvatar(FriendListItem friend, {double size = 38}) {
    return FriendAvatar(
      friendUid: friend.uid,
      skinPackageId: friend.skinPackageId,
      size: size,
    );
  }

  TaskDraftSharedPartner? _sharedPartnerForUid(String uid) {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) return null;
    for (final friend in _friends) {
      if (friend.uid == normalizedUid) {
        final summarizedStatus = _sharedPartnerSummaries[normalizedUid]?.status;
        return TaskDraftSharedPartner(
          uid: friend.uid,
          email: friend.email,
          displayName: friend.displayName,
          status: _stagedRemoveFriendUids.contains(normalizedUid)
              ? 'willRemove'
              : _stagedResendFriendUids.contains(normalizedUid)
              ? 'willResend'
              : summarizedStatus,
        );
      }
    }
    final summary = _sharedPartnerSummaries[normalizedUid];
    if (summary == null) return null;
    if (_stagedRemoveFriendUids.contains(normalizedUid)) {
      return TaskDraftSharedPartner(
        uid: summary.uid,
        email: summary.email,
        displayName: summary.displayName,
        status: 'willRemove',
      );
    }
    if (!_stagedResendFriendUids.contains(normalizedUid)) return summary;
    return TaskDraftSharedPartner(
      uid: summary.uid,
      email: summary.email,
      displayName: summary.displayName,
      status: 'willResend',
    );
  }

  List<TaskDraftSharedPartner> _selectedSharedPartners() {
    final partnerUids = <String>{
      ..._selectedFriendUids,
      ..._sharedPartnerSummaries.keys,
    };
    final partners = partnerUids
        .map(_sharedPartnerForUid)
        .whereType<TaskDraftSharedPartner>()
        .toList(growable: false);
    return partners..sort(
      (a, b) =>
          a.displayLabel.toLowerCase().compareTo(b.displayLabel.toLowerCase()),
    );
  }

  Widget _partnerAvatar(TaskDraftSharedPartner partner, {double size = 38}) {
    return FriendAvatar(
      friendUid: partner.uid,
      skinPackageId: _skinPackageForFriendUid(partner.uid),
      size: size,
    );
  }

  String? _skinPackageForFriendUid(String uid) {
    for (final friend in _friends) {
      if (friend.uid == uid) return friend.skinPackageId;
    }
    return null;
  }

  Widget _partnerLabel(
    TaskDraftSharedPartner partner,
    TextTheme textTheme, {
    String? statusText,
    Color? statusColor,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            partner.displayLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (partner.displayLabel != partner.email)
            Text(
              partner.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall,
            ),
          if (statusText != null)
            Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }

  Widget _friendLabel(
    FriendListItem friend,
    TextTheme textTheme, {
    String? statusText,
    Color? statusColor,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            friend.displayLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (friend.displayLabel != friend.email)
            Text(
              friend.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall,
            ),
          if (statusText != null)
            Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }

  Widget _sharedPartnerChip(
    TaskDraftSharedPartner partner,
    ThemeData theme, {
    bool input = false,
  }) {
    final isPending = _pendingSharedFriendUids.contains(partner.uid);
    final statusText =
        partner.statusLabel ??
        (isPending
            ? 'Pending invite'
            : input &&
                  _selectedFriendUids.contains(partner.uid) &&
                  !_sharedPartnerSummaries.containsKey(partner.uid)
            ? 'Will invite'
            : null);
    final canResend = input && _canResendSharedPartner(partner);
    final canRemove = input && _canRemoveSharedPartner(partner);
    final canToggle = input && _canToggleSharedPartner(partner);
    final actionStatusText = canResend
        ? '$statusText - tap to resend'
        : canRemove
        ? '${statusText ?? 'Shared'} - tap to remove'
        : statusText;
    final label = _partnerLabel(
      partner,
      theme.textTheme,
      statusText: actionStatusText,
      statusColor: _sharedPartnerStatusColor(partner, theme),
    );
    final selected =
        _selectedFriendUids.contains(partner.uid) ||
        _stagedRemoveFriendUids.contains(partner.uid);
    return _sharedPartnerTile(
      theme: theme,
      avatar: _partnerAvatar(partner),
      label: label,
      selected: selected,
      trailingIcon: canResend
          ? Icons.send_rounded
          : canRemove
          ? Icons.person_remove_rounded
          : null,
      trailingColor: canResend
          ? theme.colorScheme.primary
          : canRemove
          ? theme.colorScheme.error
          : null,
      onTap: input && canToggle ? () => _toggleSharedPartner(partner) : null,
    );
  }

  Widget _sharedFriendSearchTile(FriendListItem friend, ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return _sharedPartnerTile(
      theme: theme,
      avatar: _friendAvatar(friend),
      label: _friendLabel(friend, theme.textTheme),
      selected: false,
      onTap: () {
        setState(() {
          _selectedFriendUids.add(friend.uid);
          _pendingSharedFriendUids.remove(friend.uid);
        });
      },
      borderColor: colorScheme.outline.withValues(alpha: 0.45),
    );
  }

  Widget _sharedPartnerTile({
    required ThemeData theme,
    required Widget avatar,
    required Widget label,
    required bool selected,
    VoidCallback? onTap,
    IconData? trailingIcon,
    Color? trailingColor,
    Color? borderColor,
  }) {
    final colorScheme = theme.colorScheme;
    final resolvedBorderColor =
        borderColor ??
        (selected
            ? colorScheme.primary.withValues(alpha: 0.45)
            : colorScheme.outlineVariant);
    final backgroundColor = selected
        ? colorScheme.primaryContainer.withValues(alpha: 0.28)
        : colorScheme.surfaceContainerLowest;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 196,
        maxWidth: 268,
        minHeight: 76,
      ),
      child: Material(
        color: backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: resolvedBorderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 40, height: 40, child: Center(child: avatar)),
                const SizedBox(width: 10),
                Flexible(child: label),
                if (trailingIcon != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailingIcon, size: 18, color: trailingColor),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _canResendSharedPartner(TaskDraftSharedPartner partner) {
    return widget.canResendSharedPartners &&
        widget.canEdit &&
        partner.isHistoricalOnly &&
        !_selectedFriendUids.contains(partner.uid) &&
        !_stagedRemoveFriendUids.contains(partner.uid) &&
        _friends.any((friend) => friend.uid == partner.uid);
  }

  bool _canRemoveSharedPartner(TaskDraftSharedPartner partner) {
    if (!widget.canResendSharedPartners || !widget.canEdit) return false;
    if (!_sharedPartnerSummaries.containsKey(partner.uid)) return false;
    if (partner.isHistoricalOnly) return false;
    if (_pendingSharedFriendUids.contains(partner.uid)) return false;
    if (_stagedResendFriendUids.contains(partner.uid)) return false;
    return _selectedFriendUids.contains(partner.uid);
  }

  bool _canToggleSharedPartner(TaskDraftSharedPartner partner) {
    if (!widget.canEdit) return false;
    if (_stagedRemoveFriendUids.contains(partner.uid)) return true;
    if (_canResendSharedPartner(partner)) return true;
    if (_stagedResendFriendUids.contains(partner.uid)) return true;
    if (_canRemoveSharedPartner(partner)) return true;
    return _selectedFriendUids.contains(partner.uid) &&
        !_sharedPartnerSummaries.containsKey(partner.uid);
  }

  void _toggleSharedPartner(TaskDraftSharedPartner partner) {
    setState(() {
      if (_stagedRemoveFriendUids.contains(partner.uid)) {
        _stagedRemoveFriendUids.remove(partner.uid);
        _selectedFriendUids.add(partner.uid);
        return;
      }
      if (_stagedResendFriendUids.contains(partner.uid)) {
        _stagedResendFriendUids.remove(partner.uid);
        _selectedFriendUids.remove(partner.uid);
        _pendingSharedFriendUids.remove(partner.uid);
        return;
      }
      if (_canRemoveSharedPartner(partner)) {
        _stagedRemoveFriendUids.add(partner.uid);
        _selectedFriendUids.remove(partner.uid);
        _pendingSharedFriendUids.remove(partner.uid);
        return;
      }
      if (_canResendSharedPartner(partner)) {
        _stagedResendFriendUids.add(partner.uid);
        _stagedRemoveFriendUids.remove(partner.uid);
        _selectedFriendUids.add(partner.uid);
        _pendingSharedFriendUids.add(partner.uid);
        return;
      }
      if (_selectedFriendUids.contains(partner.uid)) {
        _selectedFriendUids.remove(partner.uid);
        _pendingSharedFriendUids.remove(partner.uid);
      }
    });
  }

  Color _sharedPartnerStatusColor(
    TaskDraftSharedPartner partner,
    ThemeData theme,
  ) {
    return switch (partner.status) {
      'declined' ||
      'rejected' ||
      'left' ||
      'removed' ||
      'deleted' ||
      'willRemove' => theme.colorScheme.error,
      _ => theme.colorScheme.tertiary,
    };
  }

  Widget _buildSharedSessionSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final query = _friendSearchController.text.trim().toLowerCase();
    final selectedPartners = _selectedSharedPartners();
    final matchingFriends = query.isEmpty
        ? const <FriendListItem>[]
        : _friends
              .where(
                (friend) =>
                    _friendMatchesQuery(friend, query) &&
                    !_isRepresentedSharedPartner(friend.uid),
              )
              .toList(growable: false);

    if (_isLoadingFriends) {
      return const LinearProgressIndicator();
    }

    if (_friends.isEmpty) {
      return Text(
        'No confirmed friends yet.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _friendSearchController,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search by name or email',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: colorScheme.surfaceContainerLowest,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: _softFieldBorder(borderRadius: BorderRadius.circular(18)),
            enabledBorder: _softFieldBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            focusedBorder: _softFieldBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(
                color: colorScheme.primary.withValues(alpha: 0.5),
                width: 1.2,
              ),
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (selectedPartners.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: selectedPartners
                .map(
                  (partner) => _sharedPartnerChip(partner, theme, input: true),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _allowSharedFriendEditing,
            onChanged: (value) {
              setState(() {
                _allowSharedFriendEditing = value;
              });
            },
            secondary: const Icon(Icons.edit_note_outlined),
            title: const Text('Allow friends to edit'),
            subtitle: const Text('Friends can edit this shared task.'),
          ),
        ],
        const SizedBox(height: 12),
        if (query.isEmpty)
          Text(
            'Search to add a friend.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          )
        else if (matchingFriends.isEmpty)
          Text(
            'No confirmed friends match this search.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: matchingFriends
                .map((friend) => _sharedFriendSearchTile(friend, theme))
                .toList(growable: false),
          ),
      ],
    );
  }

  bool _isRepresentedSharedPartner(String uid) {
    return _selectedFriendUids.contains(uid) ||
        _pendingSharedFriendUids.contains(uid) ||
        _stagedResendFriendUids.contains(uid) ||
        _stagedRemoveFriendUids.contains(uid) ||
        _sharedPartnerSummaries.containsKey(uid);
  }

  Widget _buildEditorHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isEditMode && widget.initialDraft != null
                ? 'Edit Task'
                : widget.screenTitle == 'Task details'
                ? 'Task Details'
                : widget.screenTitle,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
              height: 1.08,
            ),
          ),
          if (widget.initialDraft != null && _isEditMode) ...[
            const SizedBox(height: 8),
            Text(
              'Update your task details',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.32,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _categoryNameForCurrentTask() {
    final selectedId = _selectedCategoryId;
    if (selectedId == null || selectedId.isEmpty) return 'General';
    for (final category in _categories) {
      if (category.id == selectedId) return category.name;
    }
    if (selectedId == kDefaultCategoryId) return 'General';
    return 'Category';
  }

  String _formatDurationLabel() {
    final duration = _readWorkDuration();
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    final parts = <String>[];
    if (hours > 0) parts.add('${hours}h');
    if (minutes > 0) parts.add('${minutes}m');
    if (seconds > 0 || parts.isEmpty) parts.add('${seconds}s');
    return parts.join(' ');
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 18, color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: valueColor ?? colors.onSurface,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsView(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final description = _descriptionController.text.trim();
    final deadline = _deadlineAt;
    final deadlineOverdue = _isDeadlineOverdue();
    final selectedPartners = _selectedSharedPartners();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TaskEditorSection(
          icon: Icons.task_alt_rounded,
          title: 'Overview',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _titleController.text.trim().isEmpty
                    ? 'Untitled task'
                    : _titleController.text.trim(),
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                  height: 1.12,
                ),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              _detailRow(
                icon: Icons.folder_rounded,
                label: 'Category',
                value: _categoryNameForCurrentTask(),
              ),
            ],
          ),
        ),
        _TaskEditorSection(
          icon: Icons.calendar_month_rounded,
          title: 'Schedule',
          child: Column(
            children: [
              _detailRow(
                icon: Icons.event_rounded,
                label: 'Date',
                value: _formatDate(_startAt),
              ),
              _detailRow(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: '${_formatTime24(_startAt)} - ${_formatTime24(_endAt)}',
              ),
              _detailRow(
                icon: Icons.timer_rounded,
                label: 'Focus duration',
                value: _formatDurationLabel(),
              ),
              if (deadline != null)
                _detailRow(
                  icon: Icons.flag_rounded,
                  label: 'Deadline',
                  value:
                      '${_formatDate(deadline)} at ${_formatTime24(deadline)}',
                  valueColor: deadlineOverdue ? colors.error : null,
                ),
            ],
          ),
        ),
        _TaskEditorSection(
          icon: Icons.shield_outlined,
          title: 'Focus Mode',
          child: AnimatedBuilder(
            animation: FocusModeStore.instance,
            builder: (context, _) {
              final store = FocusModeStore.instance;
              final blockedLabel = _focusModeEnabledForEditor
                  ? store.blockedCount == 1
                        ? 'Enabled - 1 app blocked'
                        : 'Enabled - ${store.blockedCount} apps blocked'
                  : 'Off';
              return _detailRow(
                icon: Icons.block_rounded,
                label: 'App blocking',
                value: blockedLabel,
              );
            },
          ),
        ),
        if (widget.allowFriendSharing)
          _TaskEditorSection(
            icon: Icons.group_add_rounded,
            title: 'Shared Partners',
            child: selectedPartners.isEmpty
                ? Text(
                    'No shared partners.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: selectedPartners
                        .map((partner) => _sharedPartnerChip(partner, theme))
                        .toList(growable: false),
                  ),
          ),
      ],
    );
  }

  Widget _buildSpaciousFields(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TaskEditorSection(
          icon: Icons.edit_note_rounded,
          title: 'Task Details',
          child: _buildBasicsSection(),
        ),
        _TaskEditorSection(
          icon: Icons.calendar_month_rounded,
          title: 'Schedule',
          child: _buildScheduleSection(context),
        ),
        _TaskEditorSection(
          icon: Icons.timer_rounded,
          title: 'Focus Duration',
          child: _buildFocusTimeSection(context),
        ),
        if (widget.allowFriendSharing)
          _TaskEditorSection(
            icon: Icons.group_add_rounded,
            title: widget.initialDraft == null
                ? 'Shared Session'
                : 'Add Shared Partners',
            child: _buildSharedSessionSection(context),
          ),
      ],
    );
  }

  Widget _buildEditorActions(BuildContext context) {
    if (!_isEditMode) return const SizedBox.shrink();
    final isExistingTask = widget.initialDraft != null;
    final cancelAction = _isSaving
        ? null
        : isExistingTask
        ? _cancelEditMode
        : () => Navigator.of(context).pop();
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 24),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: cancelAction,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _TaskEditorPrimaryButton(
              label: _isSaving ? 'Saving...' : widget.submitLabel,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartFocusAction(BuildContext context) {
    final onStartFocus = widget.onStartFocus;
    if (_isEditMode || widget.initialDraft == null || onStartFocus == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 24),
      child: _TaskEditorPrimaryButton(
        icon: Icons.play_arrow_rounded,
        label: 'Start Focus',
        onPressed: onStartFocus,
      ),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLight = colors.brightness == Brightness.light;
    final background = isLight ? _editorLightBackground : colors.surface;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(
          _isEditMode
              ? widget.initialDraft == null
                    ? 'New Task'
                    : 'Edit Task'
              : 'Task Details',
        ),
        backgroundColor: background,
        surfaceTintColor: colors.surfaceTint,
        elevation: 0,
        actions: [
          if (!_isEditMode && widget.initialDraft != null) ...[
            if (widget.canEdit)
              IconButton(
                tooltip: 'Edit task',
                onPressed: _enterEditMode,
                icon: const Icon(Icons.edit_outlined),
              ),
            if (widget.onDelete != null)
              IconButton(
                tooltip: 'Delete task',
                onPressed: _confirmDelete,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                children: [
                  _buildEditorHeader(context),
                  if (_isEditMode)
                    _buildSpaciousFields(context)
                  else
                    _buildDetailsView(context),
                  _buildStartFocusAction(context),
                  _buildEditorActions(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _buildScreen(context);
  }
}

class _TaskEditorSection extends StatelessWidget {
  const _TaskEditorSection({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = colors.brightness == Brightness.light;
    final cardColor = isLight ? Colors.white : colors.surfaceContainerLow;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: isLight ? 0.06 : 0.18),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 18, color: colors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    );
  }
}

class _PressableSurface extends StatefulWidget {
  const _PressableSurface({
    required this.color,
    required this.borderRadius,
    required this.child,
    this.onTap,
  });

  final Color color;
  final BorderRadius borderRadius;
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_PressableSurface> createState() => _PressableSurfaceState();
}

class _PressableSurfaceState extends State<_PressableSurface> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() {
      _pressed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: widget.borderRadius,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.borderRadius,
          child: InkWell(
            borderRadius: widget.borderRadius,
            onTap: widget.onTap,
            onHighlightChanged: _setPressed,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _TaskEditorPrimaryButton extends StatelessWidget {
  const _TaskEditorPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.check_rounded,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      color: colorScheme.onPrimary,
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colorScheme.primary, colorScheme.tertiary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: SizedBox(
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: colorScheme.onPrimary, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _friendMatchesQuery(FriendListItem friend, String query) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  final email = friend.email.toLowerCase();
  final emailName = email.split('@').first;
  final displayName = friend.displayName?.toLowerCase() ?? '';
  return friend.uid.toLowerCase().contains(normalized) ||
      displayName.contains(normalized) ||
      emailName.contains(normalized) ||
      email.contains(normalized);
}
