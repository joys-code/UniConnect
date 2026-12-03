import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/time_utils.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/course.dart';
import '../../data/models/user_role.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/course_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin form to create or edit a department class slot with semester filtering,
/// clash detection, field validation, and live student preview.
class LabScheduleFormScreen extends StatefulWidget {
  const LabScheduleFormScreen({
    super.key,
    this.existing,
    this.initialSemester,
    this.initialCourseCode,
  });

  final ClassSchedule? existing;
  final int? initialSemester;
  final String? initialCourseCode;

  @override
  State<LabScheduleFormScreen> createState() => _LabScheduleFormScreenState();
}

class _LabScheduleFormScreenState extends State<LabScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _room = TextEditingController(
    text: widget.existing?.room ?? '',
  );

  late int? _semesterFilter = widget.initialSemester;
  late String? _courseCode =
      widget.existing?.courseCode ?? widget.initialCourseCode;
  late String? _teacherId = widget.existing?.teacherId;
  late WeekDay _day =
      widget.existing?.day ?? WeekDayX.fromDateTime(DateTime.now());
  late int _start = widget.existing?.startMinutes ?? 9 * 60;
  late int _end = widget.existing?.endMinutes ?? 10 * 60 + 30;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  ClassSchedule _buildDraft() => ClassSchedule(
    id: widget.existing?.id ?? IdGenerator.next('sch'),
    courseCode: _courseCode ?? '',
    teacherId: _teacherId ?? '',
    day: _day,
    startMinutes: _start,
    endMinutes: _end,
    room: _room.text.trim(),
  );

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeUtils.toTimeOfDay(start ? _start : _end),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final minutes = TimeUtils.fromTimeOfDay(picked);
      if (start) {
        final duration = _end - _start;
        _start = minutes;
        if (duration > 0 && minutes + duration < 24 * 60) {
          _end = minutes + duration;
        }
      } else {
        _end = minutes;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<ScheduleProvider>();
    final item = _buildDraft();
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(item) : provider.add(item),
      success: _isEdit ? 'Class updated' : 'Class added to routine',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.labAdmin,
      requireDepartment: true,
      builder: (context, user) {
        final colors = AppColors.of(context);
        final typography = AppTypography.of(context);
        final dept = user.department;
        final deptCode = dept?.code ?? 'DEPT';
        final deptName = dept?.name ?? 'Assigned Department';

        final allCourses =
            List<Course>.of(context.watch<CourseProvider>().items)
              ..sort((a, b) {
                final bySem = a.semester.compareTo(b.semester);
                if (bySem != 0) return bySem;
                return Course.compact(a.code).compareTo(Course.compact(b.code));
              });

        final deptTeachers =
            context
                .watch<TeacherProvider>()
                .items
                .where(
                  (teacher) =>
                      dept == null ||
                      teacher.department.isEmpty ||
                      teacher.department == dept.name,
                )
                .toList()
              ..sort((a, b) => a.name.compareTo(b.name));

        final wrongTeacher =
            _isEdit &&
            dept != null &&
            widget.existing!.teacherId.isNotEmpty &&
            !deptTeachers.any(
              (teacher) => teacher.id == widget.existing!.teacherId,
            ) &&
            context.read<TeacherProvider>().items.any(
              (teacher) => teacher.id == widget.existing!.teacherId,
            );
        final wrongCourse =
            _isEdit &&
            allCourses.isNotEmpty &&
            !allCourses.any(
              (c) =>
                  SyllabusService.sameCode(c.code, widget.existing!.courseCode),
            );

        if (wrongTeacher || wrongCourse) {
          return Scaffold(
            appBar: AppBar(title: const Text('Edit Class Slot')),
            body: const ErrorState(
              title: 'Access restricted',
              message: 'Lab admins can only edit class schedules inside their own department.',
            ),
          );
        }

        final semesterOptions = <int>{
          for (final c in allCourses) c.semester,
        }.toList()..sort();

        final visibleCourses = _semesterFilter == null
            ? allCourses
            : allCourses.where((c) => c.semester == _semesterFilter).toList();

        final selectedCourse = _courseCode == null
            ? null
            : allCourses.where((c) => c.code == _courseCode).firstOrNull;
        final selectedTeacher = _teacherId == null
            ? null
            : deptTeachers
                  .where((teacher) => teacher.id == _teacherId)
                  .firstOrNull;

        final draftForCheck = (_courseCode != null && _teacherId != null)
            ? ClassSchedule(
                id: widget.existing?.id ?? 'draft',
                courseCode: _courseCode!,
                teacherId: _teacherId!,
                day: _day,
                startMinutes: _start,
                endMinutes: _end,
                room: _room.text.trim(),
              )
            : null;

        final conflict =
            draftForCheck == null ||
                draftForCheck.room.isEmpty ||
                _end <= _start
            ? null
            : context.watch<ScheduleProvider>().findConflict(draftForCheck);

        final previewSlot = ClassSchedule(
          id: 'preview',
          courseCode: selectedCourse?.code ?? 'CSE 101',
          teacherId: selectedTeacher?.id ?? '',
          day: _day,
          startMinutes: _start,
          endMinutes: _end,
          room: _room.text.trim().isEmpty ? 'Room TBA' : _room.text.trim(),
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(_isEdit ? 'Edit Class Slot' : 'Add Class Slot'),
          ),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageBreadcrumbHeader(
                    breadcrumbs: const ['Lab Admin', 'Class Routine'],
                    title: _isEdit ? 'Edit Class Slot' : 'Add Class Slot',
                    subtitle:
                        'Schedule classes for any semester in $deptName ($deptCode).',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (semesterOptions.isNotEmpty) ...[
                    Text('Filter by semester', style: typography.label),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: _semesterFilter == null,
                          onSelected: (_) =>
                              setState(() => _semesterFilter = null),
                        ),
                        for (final sem in semesterOptions)
                          ChoiceChip(
                            label: Text('Sem $sem'),
                            selected: _semesterFilter == sem,
                            onSelected: (_) => setState(() {
                              _semesterFilter = sem;
                              if (_courseCode != null &&
                                  !allCourses.any(
                                    (c) =>
                                        c.code == _courseCode &&
                                        c.semester == sem,
                                  )) {
                                _courseCode = null;
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  FormField<String?>(
                    initialValue: _courseCode,
                    validator: (_) =>
                        _courseCode == null ? 'Course is required' : null,
                    builder: (field) => InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Course',
                        prefixIcon: const Icon(Icons.menu_book_outlined),
                        errorText: field.errorText,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          key: const Key('schedule-course-dropdown'),
                          value:
                              visibleCourses.any((c) => c.code == _courseCode)
                              ? _courseCode
                              : null,
                          isExpanded: true,
                          isDense: true,
                          style: typography.body,
                          items: [
                            for (final c in visibleCourses)
                              DropdownMenuItem<String?>(
                                value: c.code,
                                child: Text(
                                  '${c.code} — ${c.title} (Sem ${c.semester})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            setState(() => _courseCode = v);
                            field.didChange(v);
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    key: const Key('schedule-teacher-dropdown'),
                    initialValue:
                        deptTeachers.any((teacher) => teacher.id == _teacherId)
                        ? _teacherId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Teacher',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    items: [
                      for (final teacher in deptTeachers)
                        DropdownMenuItem<String>(
                          value: teacher.id,
                          child: Text(
                            '${teacher.name} (${teacher.designation})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    validator: (v) => v == null ? 'Teacher is required' : null,
                    onChanged: (v) => setState(() => _teacherId = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Day', style: typography.labelStrong),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final d in WeekDay.values)
                        ChoiceChip(
                          key: Key('schedule-day-${d.name}'),
                          label: Text(d.short),
                          selected: _day == d,
                          onSelected: (_) => setState(() => _day = d),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FormField<int>(
                    initialValue: _end - _start,
                    validator: (_) => _end <= _start
                        ? 'End time must be after start time'
                        : null,
                    builder: (field) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final startsBox = _TimePickerBox(
                              key: const Key('schedule-start-time'),
                              label: 'Starts',
                              value: TimeUtils.format(_start),
                              onTap: () => _pickTime(start: true),
                            );
                            final endsBox = _TimePickerBox(
                              key: const Key('schedule-end-time'),
                              label: 'Ends',
                              value: TimeUtils.format(_end),
                              hasError: _end <= _start,
                              onTap: () => _pickTime(start: false),
                            );
                            if (constraints.maxWidth < 290) {
                              return Column(
                                children: [
                                  startsBox,
                                  const SizedBox(height: AppSpacing.sm),
                                  endsBox,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: startsBox),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(child: endsBox),
                              ],
                            );
                          },
                        ),
                        if (field.hasError) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            field.errorText!,
                            style: typography.caption.copyWith(
                              color: colors.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('schedule-room-field'),
                    controller: _room,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => Validators.required(v, 'Room'),
                    decoration: const InputDecoration(
                      labelText: 'Room',
                      hintText: 'e.g. Room 301 or Lab 1',
                      prefixIcon: Icon(Icons.meeting_room_outlined),
                    ),
                  ),
                  if (conflict != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    AppBanner.error(title: 'Schedule clash', message: conflict),
                  ] else if (draftForCheck != null &&
                      draftForCheck.room.isNotEmpty &&
                      _end > _start) ...[
                    const SizedBox(height: AppSpacing.md),
                    const AppBanner.primary(
                      title: 'Slot available',
                      message:
                          'Room and teacher are free during this time window.',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  StudentPreviewBox(
                    title: 'How students see this class slot',
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      child: StudentClassSlotPreviewRow(
                        slot: previewSlot,
                        courseTitle:
                            selectedCourse?.title ?? 'Select a course above',
                        teacherName:
                            selectedTeacher?.name ?? 'Select a teacher above',
                        showDay: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    key: const Key('save-schedule-button'),
                    label: _isEdit ? 'Save changes' : 'Add to routine',
                    icon: Icons.save_outlined,
                    isLoading: _busy,
                    onPressed: conflict != null ? null : _save,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TimePickerBox extends StatelessWidget {
  const _TimePickerBox({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.hasError = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool hasError;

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
          enabledBorder: hasError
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
