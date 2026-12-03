import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/time_utils.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/exam.dart';
import '../../../data/models/user_role.dart';
import '../../../providers/course_provider.dart';
import '../../../providers/exam_provider.dart';
import '../../auth/auth_guard.dart';

/// Admin: add or edit a mid-term / final exam of a course.
class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({super.key, this.existing, this.initialCourseCode});

  final Exam? existing;
  final String? initialCourseCode;

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late String? _courseCode =
      widget.existing?.courseCode ?? widget.initialCourseCode;
  late ExamType _type = widget.existing?.type ?? ExamType.midTerm;
  late DateTime? _date = widget.existing?.date;
  late int _start = widget.existing?.startMinutes ?? 10 * 60;
  late int _end = widget.existing?.endMinutes ?? 12 * 60;
  late final _room = TextEditingController(text: widget.existing?.room);
  late final _note = TextEditingController(text: widget.existing?.note);
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _room.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeUtils.toTimeOfDay(start ? _start : _end),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final m = TimeUtils.fromTimeOfDay(picked);
      start ? _start = m : _end = m;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_date == null) {
      showAppSnack(context, 'Choose the exam date.', error: true);
      return;
    }
    setState(() => _busy = true);
    final provider = context.read<ExamProvider>();
    final exam = Exam(
      id: widget.existing?.id ?? IdGenerator.next('exm'),
      courseCode: _courseCode!,
      type: _type,
      date: _date!,
      startMinutes: _start,
      endMinutes: _end,
      room: _room.text.trim(),
      note: _note.text.trim(),
    );
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(exam) : provider.add(exam),
      success: _isEdit ? 'Exam updated' : 'Exam added',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, _) {
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final courses = context.watch<CourseProvider>().items;
        final badTime = _end <= _start;
        return Scaffold(
          appBar: AppBar(title: Text(_isEdit ? 'Edit exam' : 'Add exam')),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: AppSpacing.screenPadding,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: courses.any((item) => item.code == _courseCode)
                      ? _courseCode
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Course',
                    prefixIcon: Icon(Icons.menu_book_outlined),
                  ),
                  items: [
                    for (final item in courses)
                      DropdownMenuItem(
                        value: item.code,
                        child: Text(
                          '${item.code} — ${item.title}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  validator: (v) => v == null ? 'Choose a course' : null,
                  onChanged: (v) => setState(() => _courseCode = v),
                ),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<ExamType>(
                  segments: [
                    for (final et in ExamType.values)
                      ButtonSegment(value: et, label: Text(et.label)),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() => _type = s.first),
                ),
                const SizedBox(height: AppSpacing.md),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: AppRadii.input,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Date',
                      prefixIcon: Icon(Icons.event_rounded),
                    ),
                    child: Text(
                      _date == null ? 'Choose date' : Exam.formatDate(_date!),
                      style: _date == null ? t.bodySecondary : t.body,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final starts = _TimeBox(
                      label: 'Starts',
                      value: TimeUtils.format(_start),
                      onTap: () => _pickTime(start: true),
                    );
                    final ends = _TimeBox(
                      label: 'Ends',
                      value: TimeUtils.format(_end),
                      error: badTime,
                      onTap: () => _pickTime(start: false),
                    );
                    if (constraints.maxWidth < 290) {
                      return Column(
                        children: [
                          starts,
                          const SizedBox(height: AppSpacing.sm),
                          ends,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: starts),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: ends),
                      ],
                    );
                  },
                ),
                if (badTime)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'End time must be after start time',
                      style: t.caption.copyWith(color: c.error),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _room,
                  decoration: const InputDecoration(
                    labelText: 'Room / hall (optional)',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _note,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. Chapters 1–4',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: _busy || badTime ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(_isEdit ? 'Save changes' : 'Add exam'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.label,
    required this.value,
    required this.onTap,
    this.error = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.input,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule_rounded),
          enabledBorder: error
              ? OutlineInputBorder(
                  borderRadius: AppRadii.input,
                  borderSide: BorderSide(
                    color: c.error,
                    width: AppBorders.width,
                  ),
                )
              : null,
        ),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.body.copyWith(fontFeatures: AppTypography.tabularFigures),
        ),
      ),
    );
  }
}
