import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/time_utils.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/info_banner.dart';
import '../../../data/models/class_schedule.dart';
import '../../../data/models/user_role.dart';
import '../../../providers/course_provider.dart';
import '../../../providers/schedule_provider.dart';
import '../../../providers/teacher_provider.dart';
import '../../auth/auth_guard.dart';

/// Admin: add or edit one class in the routine.
/// Shows a live warning if the room or teacher is already busy.
class ScheduleFormScreen extends StatefulWidget {
  const ScheduleFormScreen({
    super.key,
    this.existing,
    this.initialCourseCode,
    this.initialTeacherId,
    this.initialDay,
  });

  final ClassSchedule? existing;
  final String? initialCourseCode;
  final String? initialTeacherId;
  final WeekDay? initialDay;

  @override
  State<ScheduleFormScreen> createState() => _ScheduleFormScreenState();
}

class _ScheduleFormScreenState extends State<ScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _room = TextEditingController(text: widget.existing?.room ?? '');
  late String? _courseCode =
      widget.existing?.courseCode ?? widget.initialCourseCode;
  late String? _teacherId =
      widget.existing?.teacherId ?? widget.initialTeacherId;
  late WeekDay _day =
      widget.existing?.day ??
      widget.initialDay ??
      WeekDayX.fromDateTime(DateTime.now());
  late int _start = widget.existing?.startMinutes ?? 9 * 60;
  late int _end = widget.existing?.endMinutes ?? 10 * 60 + 30;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  ClassSchedule? get _draft {
    if (_courseCode == null || _teacherId == null) return null;
    return ClassSchedule(
      id: widget.existing?.id ?? 'draft',
      courseCode: _courseCode!,
      teacherId: _teacherId!,
      day: _day,
      startMinutes: _start,
      endMinutes: _end,
      room: _room.text.trim(),
    );
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeUtils.toTimeOfDay(start ? _start : _end),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final m = TimeUtils.fromTimeOfDay(picked);
      if (start) {
        final length = _end - _start;
        _start = m;
        // Keep the same class length when moving the start time.
        if (length > 0 && m + length < 24 * 60) _end = m + length;
      } else {
        _end = m;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<ScheduleProvider>();
    final draft = _draft!;
    final item = _isEdit ? draft : draft.copyWithId(IdGenerator.next('sch'));
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(item) : provider.add(item),
      success: _isEdit ? 'Class updated' : 'Class added to routine',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, _) {
        final colors = AppColors.of(context);
        final typography = AppTypography.of(context);
        final courses = context.watch<CourseProvider>().items;
        final teachers = context.watch<TeacherProvider>().items;
        final draft = _draft;
        final conflict = draft == null || draft.room.isEmpty
            ? null
            : context.watch<ScheduleProvider>().findConflict(draft);
        final badTime = _end <= _start;

        return Scaffold(
          appBar: AppBar(title: Text(_isEdit ? 'Edit class' : 'Add class')),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: AppSpacing.screenPadding,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: courses.any((c) => c.code == _courseCode)
                      ? _courseCode
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Course',
                    prefixIcon: Icon(Icons.menu_book_outlined),
                  ),
                  items: [
                    for (final c in courses)
                      DropdownMenuItem(
                        value: c.code,
                        child: Text(
                          '${c.code} — ${c.title}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  validator: (v) => v == null ? 'Choose a course' : null,
                  onChanged: (v) => setState(() => _courseCode = v),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: teachers.any((t) => t.id == _teacherId)
                      ? _teacherId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Teacher',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  items: [
                    for (final t in teachers)
                      DropdownMenuItem(
                        value: t.id,
                        child: Text(
                          '${t.name} (${t.designation})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  validator: (v) => v == null ? 'Choose a teacher' : null,
                  onChanged: (v) => setState(() => _teacherId = v),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Day', style: typography.labelStrong),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final d in WeekDay.values)
                      ChoiceChip(
                        label: Text(d.short),
                        selected: _day == d,
                        onSelected: (_) => setState(() => _day = d),
                      ),
                  ],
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
                      style: typography.caption.copyWith(color: colors.error),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _room,
                  onChanged: (_) => setState(() {}),
                  validator: (v) => Validators.required(v, 'Room'),
                  decoration: const InputDecoration(
                    labelText: 'Room',
                    hintText: 'e.g. Room 301 or Lab 2',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (conflict != null)
                  AppBanner.error(title: 'Time clash', message: conflict)
                else if (draft != null && draft.room.isNotEmpty && !badTime)
                  const AppBanner.primary(
                    title: 'Slot available',
                    message: 'Room and teacher are free at this time.',
                  ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: conflict != null || badTime ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(_isEdit ? 'Save changes' : 'Add to routine'),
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

extension on ClassSchedule {
  ClassSchedule copyWithId(String id) => ClassSchedule(
    id: id,
    courseCode: courseCode,
    teacherId: teacherId,
    day: day,
    startMinutes: startMinutes,
    endMinutes: endMinutes,
    room: room,
  );
}
