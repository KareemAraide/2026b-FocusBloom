import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../friends/data/friends_service.dart';
import '../../friends/models/friend_models.dart';

Future<TaskDraft?> showTaskEditorDialog({
  required BuildContext context,
  required DateTime initialStartAt,
  TaskDraft? initialDraft,
  bool allowFriendSharing = false,
}) {
  return showDialog<TaskDraft>(
    context: context,
    builder: (context) {
      return _TaskEditorDialog(
        initialStartAt: initialStartAt,
        initialDraft: initialDraft,
        allowFriendSharing: allowFriendSharing,
      );
    },
  );
}

class _TaskEditorDialog extends StatefulWidget {
  const _TaskEditorDialog({
    required this.initialStartAt,
    this.initialDraft,
    required this.allowFriendSharing,
  });

  final DateTime initialStartAt;
  final TaskDraft? initialDraft;
  final bool allowFriendSharing;

  @override
  State<_TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends State<_TaskEditorDialog> {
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
  bool _isLoadingCategories = true;
  bool _isLoadingFriends = false;
  bool _allowSharedFriendEditing = false;
  List<TaskCategory> _categories = const <TaskCategory>[];
  List<FriendListItem> _friends = const <FriendListItem>[];
  final Set<String> _selectedFriendUids = <String>{};
  String? _selectedCategoryId;
  StreamSubscription<List<TaskCategory>>? _categoriesSubscription;
  StreamSubscription<List<FriendListItem>>? _friendsSubscription;

  @override
  void initState() {
    super.initState();
    final baseDraft = widget.initialDraft;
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
    _setWorkFromDuration(initialDuration);

    _endAt = _startAt.add(_readWorkDuration());
    _selectedCategoryId = baseDraft?.categoryId;
    _bindCategories();
    if (widget.allowFriendSharing) {
      _bindFriends();
    }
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
            (uid) => !friends.any((friend) => friend.uid == uid),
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
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = (totalSeconds ~/ 3600).clamp(0, 99);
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
    final hours = _readPart(_hoursController).clamp(0, 99);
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
    });
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final base = _deadlineAt ?? _startAt;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null) return;

    final pickedTime = await _show24hPicker(
      TimeOfDay(hour: base.hour, minute: base.minute),
    );
    if (pickedTime == null) return;

    setState(() {
      _deadlineAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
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

  String? _validateWorkParts() {
    final hours = int.tryParse(_hoursController.text.trim());
    final minutes = int.tryParse(_minutesController.text.trim());
    final seconds = int.tryParse(_secondsController.text.trim());

    if (hours == null || minutes == null || seconds == null) {
      return 'Work time must be numeric.';
    }
    if (hours < 0 || hours > 99) {
      return 'Hours must be 00-99.';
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

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final workError = _validateWorkParts();
    if (workError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(workError)));
      return;
    }

    final workDuration = _readWorkDuration();
    final workSeconds = workDuration.inSeconds;
    final resolvedEndAt = _startAt.add(workDuration);

    Navigator.of(context).pop(
      TaskDraft(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        startAt: _startAt,
        endAt: resolvedEndAt,
        workTimeSeconds: workSeconds,
        categoryId: _selectedCategoryId ?? kDefaultCategoryId,
        deadlineAt: _deadlineAt,
        sharedFriendUids: _selectedFriendUids.toList(growable: false),
        sharedSessionInviteeCanEdit:
            _selectedFriendUids.isNotEmpty && _allowSharedFriendEditing,
      ),
    );
  }

  Widget _timeBox({
    required TextEditingController controller,
    required String label,
  }) {
    return Expanded(
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          hintText: '00',
        ),
        onChanged: (_) => _onWorkPartsChanged(),
        validator: (value) {
          if ((value ?? '').trim().isEmpty) return 'Required';
          return null;
        },
      ),
    );
  }

  Widget _buildShareWithFriendsSection(BuildContext context) {
    final theme = Theme.of(context);
    if (!widget.allowFriendSharing) {
      return const SizedBox.shrink();
    }
    final query = _friendSearchController.text.trim().toLowerCase();
    final selectedFriends = _friends
        .where((friend) => _selectedFriendUids.contains(friend.uid))
        .toList(growable: false);
    final matchingFriends = query.isEmpty
        ? const <FriendListItem>[]
        : _friends
              .where((friend) => _friendMatchesQuery(friend, query))
              .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              Icons.group_add_outlined,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              widget.initialDraft == null
                  ? 'Share with friends'
                  : 'Add shared partners',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_isLoadingFriends)
          const LinearProgressIndicator()
        else if (_friends.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'No confirmed friends yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else ...[
          TextField(
            controller: _friendSearchController,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: 'Search by name or email',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (selectedFriends.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: selectedFriends
                  .map(
                    (friend) => InputChip(
                      avatar: CircleAvatar(
                        child: Text(_initialFor(friend.displayLabel)),
                      ),
                      label: ConstrainedBox(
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
                                style: theme.textTheme.labelSmall,
                              ),
                          ],
                        ),
                      ),
                      onDeleted: () {
                        setState(() {
                          _selectedFriendUids.remove(friend.uid);
                        });
                      },
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allowSharedFriendEditing,
              onChanged: (value) {
                setState(() {
                  _allowSharedFriendEditing = value;
                });
              },
              secondary: const Icon(Icons.edit_note_outlined),
              title: const Text('Friend can edit their copy'),
              subtitle: const Text(
                'They can change the accepted task details.',
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (query.isEmpty)
            Text(
              'Search to add a friend.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            )
          else if (matchingFriends.isEmpty)
            Text(
              'No confirmed friends match this search.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: matchingFriends
                  .map((friend) {
                    final selected = _selectedFriendUids.contains(friend.uid);
                    return FilterChip(
                      selected: selected,
                      avatar: CircleAvatar(
                        child: Text(_initialFor(friend.displayLabel)),
                      ),
                      label: ConstrainedBox(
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
                                style: theme.textTheme.labelSmall,
                              ),
                          ],
                        ),
                      ),
                      onSelected: (value) {
                        setState(() {
                          if (value) {
                            _selectedFriendUids.add(friend.uid);
                          } else {
                            _selectedFriendUids.remove(friend.uid);
                          }
                        });
                      },
                    );
                  })
                  .toList(growable: false),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDeadlineOverdue = _isDeadlineOverdue();
    final deadlineForeground = isDeadlineOverdue ? colorScheme.error : null;

    return AlertDialog(
      title: const Text('Task'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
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
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    border: OutlineInputBorder(),
                  ),
                  minLines: 2,
                  maxLines: 4,
                ),
                const SizedBox(height: 12),
                if (_isLoadingCategories)
                  const LinearProgressIndicator()
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue:
                              _categories.any(
                                (category) =>
                                    category.id == _selectedCategoryId,
                              )
                              ? _selectedCategoryId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            ..._categories.map(
                              (category) => DropdownMenuItem<String>(
                                value: category.id,
                                child: Text(category.name),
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
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Manage categories',
                        onPressed: _openManageCategories,
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: isDeadlineOverdue
                            ? OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.error,
                                side: BorderSide(color: colorScheme.error),
                              )
                            : null,
                        onPressed: _pickDeadline,
                        icon: const Icon(Icons.flag_outlined),
                        label: Text(
                          _deadlineAt == null
                              ? 'Set Deadline (Optional)'
                              : 'Deadline ${_formatDate(_deadlineAt!)} ${_formatTime24(_deadlineAt!)}',
                          style: deadlineForeground == null
                              ? null
                              : TextStyle(color: deadlineForeground),
                        ),
                      ),
                    ),
                    if (_deadlineAt != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Clear deadline',
                        onPressed: () {
                          setState(() {
                            _deadlineAt = null;
                          });
                        },
                        icon: const Icon(Icons.clear),
                      ),
                    ],
                  ],
                ),
                if (isDeadlineOverdue) ...[
                  const SizedBox(height: 6),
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.event_outlined),
                        label: Text(_formatDate(_startAt)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickStartTime,
                        icon: const Icon(Icons.schedule_outlined),
                        label: Text('Start ${_formatTime24(_startAt)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickEndTime,
                        icon: const Icon(Icons.schedule_send_outlined),
                        label: Text('End ${_formatTime24(_endAt)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Work Time',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _timeBox(controller: _hoursController, label: 'HH'),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(':', style: TextStyle(fontSize: 18)),
                    ),
                    _timeBox(controller: _minutesController, label: 'MM'),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(':', style: TextStyle(fontSize: 18)),
                    ),
                    _timeBox(controller: _secondsController, label: 'SS'),
                  ],
                ),
                _buildShareWithFriendsSection(context),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

String _initialFor(String email) {
  final trimmed = email.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed[0].toUpperCase();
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
