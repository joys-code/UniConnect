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
import '../../data/models/course.dart';
import '../../data/models/exam.dart';
import '../../data/models/user_role.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/course_provider.dart';
import '../../providers/exam_provider.dart';
import '../auth/auth_guard.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin form to create or edit a department Midterm or Final exam slot
/// with field validation, duplicate guard, and live student preview.
class LabExamFormScreen extends StatefulWidget {
  const LabExamFormScreen({
    super.key,
    this.existing,
    this.initialType = ExamType.midTerm,
    this.initialSemester,
    this.initialCourseCode,
  });

  final Exam? existing;
  final ExamType initialType;
  final int? initialSemester;
  final String? initialCourseCode;

  @override
  State<LabExamFormScreen> createState() => _LabExamFormScreenState();
}

class _LabExamFormScreenState extends State<LabExamFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late int? _semesterFilter = widget.initialSemester;
  late String? _courseCode =
      widget.existing?.courseCode ?? widget.initialCourseCode;
  late ExamType _type = widget.existing?.type ?? widget.initialType;
  late DateTime? _date = widget.existing?.date;
  late int _start = widget.existing?.startMinutes ?? 10 * 60;
  late int _end = widget.existing?.endMinutes ?? 12 * 60;
  late final TextEditingController _room = TextEditingController(
    text: widget.existing?.room ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.existing?.note ?? '',
  );
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _room.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate(FormFieldState<DateTime?> field) async {
    final now = DateTime.now();
    final initial = _date ?? DateTime(now.year, now.month, now.day + 1);
    final firstYear = initial.year < now.year - 1 ? initial.year : now.year - 1;
    final lastYear = initial.year > now.year + 5 ? initial.year : now.year + 5;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(firstYear),
      lastDate: DateTime(lastYear, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      field.didChange(picked);
    });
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
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(exam) : provider.add(exam),
      success: _isEdit ? 'Exam updated' : 'Exam added',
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

        final wrongCourse =
            _isEdit &&
            allCourses.isNotEmpty &&
            !allCourses.any(
              (c) =>
                  SyllabusService.sameCode(c.code, widget.existing!.courseCode),
            );
        if (wrongCourse) {
          return Scaffold(
            appBar: AppBar(title: const Text('Edit Exam')),
            body: const ErrorState(
              title: 'Access restricted',
              message: 'Lab admins can only manage exams inside their own department.',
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

        final existingExams = context.watch<ExamProvider>().items;
        final duplicateExam =
            _courseCode != null &&
            existingExams.any(
              (e) =>
                  e.id != widget.existing?.id &&
                  e.type == _type &&
                  SyllabusService.sameCode(e.courseCode, _courseCode!),
            );

        final previewExam = Exam(
          id: 'preview',
          courseCode: selectedCourse?.code ?? 'CSE 101',
          type: _type,
          date: _date ?? DateTime.now(),
          startMinutes: _start,
          endMinutes: _end,
          room: _room.text.trim().isEmpty ? 'Room TBA' : _room.text.trim(),
          note: _note.text.trim(),
        );

        return Scaffold(
          appBar: AppBar(title: Text(_isEdit ? 'Edit Exam' : 'Add Exam')),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageBreadcrumbHeader(
                    breadcrumbs: const ['Lab Admin', 'Exam Routine'],
                    title: _isEdit
                        ? 'Edit ${_type.label}'
                        : 'Add ${_type.label}',
                    subtitle:
                        'Schedule midterm or final exams for $deptName ($deptCode).',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Exam type', style: typography.labelStrong),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      ChoiceChip(
                        key: const Key('exam-type-mid'),
                        label: const Text('Midterm'),
                        selected: _type == ExamType.midTerm,
                        onSelected: (_) =>
                            setState(() => _type = ExamType.midTerm),
                      ),
                      ChoiceChip(
                        key: const Key('exam-type-final'),
                        label: const Text('Final'),
                        selected: _type == ExamType.finalExam,
                        onSelected: (_) =>
                            setState(() => _type = ExamType.finalExam),
                      ),
                    ],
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
                          key: const Key('exam-course-dropdown'),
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
                  FormField<DateTime?>(
                    initialValue: _date,
                    validator: (_) =>
                        _date == null ? 'Exam date is required' : null,
                    builder: (field) => InkWell(
                      key: const Key('exam-date-picker'),
                      onTap: () => _pickDate(field),
                      borderRadius: AppRadii.input,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Exam date',
                          prefixIcon: const Icon(Icons.event_outlined),
                          errorText: field.errorText,
                        ),
                        child: Text(
                          _date == null
                              ? 'Choose exam date'
                              : Exam.formatDate(_date!),
                          style: _date == null
                              ? typography.bodySecondary
                              : typography.body,
                        ),
                      ),
                    ),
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
                            final startsBox = _ExamTimeBox(
                              key: const Key('exam-start-time'),
                              label: 'Starts',
                              value: TimeUtils.format(_start),
                              onTap: () => _pickTime(start: true),
                            );
                            final endsBox = _ExamTimeBox(
                              key: const Key('exam-end-time'),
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
                    key: const Key('exam-room-field'),
                    controller: _room,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => Validators.required(v, 'Room'),
                    decoration: const InputDecoration(
                      labelText: 'Room / hall',
                      hintText: 'e.g. Hall 1 or Room 302',
                      prefixIcon: Icon(Icons.meeting_room_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('exam-note-field'),
                    controller: _note,
                    maxLines: 2,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      hintText: 'e.g. Chapters 1 to 4',
                      alignLabelWithHint: true,
                      prefixIcon: Icon(Icons.notes_outlined),
                    ),
                  ),
                  if (duplicateExam) ...[
                    const SizedBox(height: AppSpacing.md),
                    AppBanner.warning(
                      title: 'Duplicate exam',
                      message:
                          '$_courseCode already has a ${_type.label.toLowerCase()} entry. Edit the existing entry instead.',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  StudentPreviewBox(
                    title:
                        'How students see this ${_type.label.toLowerCase()} entry',
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      child: StudentExamPreviewRow(
                        exam: previewExam,
                        course: selectedCourse,
                        showDate: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    key: const Key('save-exam-button'),
                    label: _isEdit ? 'Save changes' : 'Save exam',
                    icon: Icons.save_outlined,
                    isLoading: _busy,
                    onPressed: duplicateExam ? null : _save,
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

class _ExamTimeBox extends StatelessWidget {
  const _ExamTimeBox({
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
