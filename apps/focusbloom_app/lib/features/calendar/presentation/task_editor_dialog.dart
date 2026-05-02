import 'package:flutter/material.dart';

import '../../../shared/models/focus_task.dart';

Future<TaskDraft?> showTaskEditorDialog({
  required BuildContext context,
  required DateTime initialStartAt,
  TaskDraft? initialDraft,
}) {
  return showDialog<TaskDraft>(
    context: context,
    builder: (context) {
      return _TaskEditorDialog(
        initialStartAt: initialStartAt,
        initialDraft: initialDraft,
      );
    },
  );
}

class _TaskEditorDialog extends StatefulWidget {
  const _TaskEditorDialog({required this.initialStartAt, this.initialDraft});

  final DateTime initialStartAt;
  final TaskDraft? initialDraft;

  @override
  State<_TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends State<_TaskEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _workMinutesController;

  late DateTime _startAt;
  late DateTime _endAt;

  @override
  void initState() {
    super.initState();
    final baseDraft = widget.initialDraft;
    _startAt = baseDraft?.startAt ?? widget.initialStartAt;
    _endAt = baseDraft?.endAt ?? _startAt.add(const Duration(minutes: 30));
    final startMinutes =
        baseDraft?.workTimeMinutes ?? _endAt.difference(_startAt).inMinutes;

    _titleController = TextEditingController(text: baseDraft?.title ?? '');
    _descriptionController = TextEditingController(
      text: baseDraft?.description ?? '',
    );
    _workMinutesController = TextEditingController(
      text: startMinutes.clamp(1, 24 * 60).toString(),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _workMinutesController.dispose();
    super.dispose();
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
      final minutes = _readWorkMinutes();
      _startAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _startAt.hour,
        _startAt.minute,
      );
      _endAt = _startAt.add(Duration(minutes: minutes));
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
      final minutes = _readWorkMinutes();
      _startAt = DateTime(
        _startAt.year,
        _startAt.month,
        _startAt.day,
        picked.hour,
        picked.minute,
      );
      _endAt = _startAt.add(Duration(minutes: minutes));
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
      _workMinutesController.text = _endAt
          .difference(_startAt)
          .inMinutes
          .toString();
    });
  }

  int _readWorkMinutes() {
    final parsed = int.tryParse(_workMinutesController.text.trim());
    if (parsed == null || parsed <= 0) {
      return 30;
    }
    return parsed.clamp(1, 24 * 60);
  }

  void _onWorkMinutesChanged(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null || parsed <= 0) return;
    setState(() {
      _endAt = _startAt.add(Duration(minutes: parsed.clamp(1, 24 * 60)));
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final minutes = _readWorkMinutes();
    final resolvedEndAt = _startAt.add(Duration(minutes: minutes));
    Navigator.of(context).pop(
      TaskDraft(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        startAt: _startAt,
        endAt: resolvedEndAt,
        workTimeMinutes: minutes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                  minLines: 2,
                  maxLines: 4,
                ),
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
                TextFormField(
                  controller: _workMinutesController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Work time (minutes)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: _onWorkMinutesChanged,
                  validator: (value) {
                    final n = int.tryParse(value?.trim() ?? '');
                    if (n == null || n <= 0) return 'Enter a positive number';
                    return null;
                  },
                ),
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
