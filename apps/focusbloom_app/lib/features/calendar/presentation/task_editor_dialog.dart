import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;

  late DateTime _startAt;
  late DateTime _endAt;

  @override
  void initState() {
    super.initState();
    final baseDraft = widget.initialDraft;
    _startAt = baseDraft?.startAt ?? widget.initialStartAt;

    _titleController = TextEditingController(text: baseDraft?.title ?? '');
    _descriptionController = TextEditingController(
      text: baseDraft?.description ?? '',
    );

    final initialDuration = Duration(
      seconds: baseDraft?.workTimeSeconds ?? 1800,
    );
    _hoursController = TextEditingController();
    _minutesController = TextEditingController();
    _secondsController = TextEditingController();
    _setWorkFromDuration(initialDuration);

    _endAt = _startAt.add(_readWorkDuration());
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Work time (HH MM SS)',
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
