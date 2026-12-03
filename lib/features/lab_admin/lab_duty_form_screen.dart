import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';
import '../../data/models/exam.dart';
import '../../data/models/teacher.dart';
import '../../data/models/teacher_duty.dart';
import '../../data/models/user_role.dart';
import '../../data/services/syllabus_service.dart';
import '../../providers/course_provider.dart';
import '../../providers/duty_provider.dart';
import '../../providers/exam_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin form to assign or edit an exam invigilation/assistant duty
/// inside the admin's own department, with validation and live student preview.
class LabDutyFormScreen extends StatefulWidget {
  const LabDutyFormScreen({super.key, this.existing, this.initialExamId});

  final TeacherDuty? existing;
  final String? initialExamId;

  @override
  State<LabDutyFormScreen> createState() => _LabDutyFormScreenState();
}

class _LabDutyFormScreenState extends State<LabDutyFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late String? _examId = widget.existing?.examId ?? widget.initialExamId;
  late String? _teacherId = widget.existing?.teacherId;
  late String _role = widget.existing?.role ?? 'invigilator';
  late String _status = widget.existing?.status ?? 'assigned';
  late final TextEditingController _note = TextEditingController(
    text: widget.existing?.note ?? '',
  );
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save({
    required Exam exam,
    required Teacher teacher,
    required String courseTitle,
    required bool isCourseTeacher,
  }) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => context.read<DutyProvider>().saveDuty(
        existing: widget.existing,
        exam: exam,
        teacher: teacher,
        courseTitle: courseTitle,
        role: _role,
        status: _status,
        note: _note.text,
        isCourseTeacher: isCourseTeacher,
      ),
      success: _isEdit ? 'Duty updated' : 'Teacher duty added',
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
        final t = AppTypography.of(context);
        final dept = user.department;
        final deptCode = dept?.code ?? 'DEPT';
        final deptName = dept?.name ?? 'Assigned Department';

        final courses = context.watch<CourseProvider>();
        final exams = context.watch<ExamProvider>().sorted;
        final schedules = context.watch<ScheduleProvider>();
        final duties = context.watch<DutyProvider>();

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

        if (_isEdit &&
            dept != null &&
            widget.existing!.teacherId.isNotEmpty &&
            !deptTeachers.any(
              (teacher) => teacher.id == widget.existing!.teacherId,
            ) &&
            context.read<TeacherProvider>().items.any(
              (teacher) => teacher.id == widget.existing!.teacherId,
            )) {
          return Scaffold(
            appBar: AppBar(title: const Text('Edit Teacher Duty')),
            body: const ErrorState(
              title: 'Access restricted',
              message: 'Lab admins can only edit duties inside their own department.',
            ),
          );
        }

        final selectedExam = _examId == null
            ? null
            : exams.where((e) => e.id == _examId).firstOrNull;
        final selectedTeacher = _teacherId == null
            ? null
            : deptTeachers
                  .where((teacher) => teacher.id == _teacherId)
                  .firstOrNull;
        final selectedCourse = selectedExam == null
            ? null
            : courses.byCode(selectedExam.courseCode);

        final isCourseTeacher =
            selectedExam != null &&
            selectedTeacher != null &&
            schedules.items.any(
              (s) =>
                  s.teacherId == selectedTeacher.id &&
                  SyllabusService.sameCode(
                    s.courseCode,
                    selectedExam.courseCode,
                  ),
            );

        final duplicate =
            selectedExam != null &&
            selectedTeacher != null &&
            duties.items.any(
              (d) =>
                  d.id != widget.existing?.id &&
                  d.examId == selectedExam.id &&
                  d.teacherId == selectedTeacher.id &&
                  d.role == _role,
            );

        final previewDuty = TeacherDuty(
          id: 'preview',
          examId: selectedExam?.id ?? '',
          teacherId: selectedTeacher?.id ?? '',
          teacherName: selectedTeacher?.name ?? 'Select a teacher above',
          teacherDesignation: selectedTeacher?.designation ?? '',
          role: _role,
          status: _status,
          note: _note.text.trim(),
          courseCode: selectedExam?.courseCode ?? 'CSE 101',
          courseTitle: selectedCourse?.title ?? '',
          examType: selectedExam?.type.apiName ?? 'mid',
          date: selectedExam != null
              ? Exam.formatIsoDate(selectedExam.date)
              : Exam.formatIsoDate(DateTime.now()),
          startMinutes: selectedExam?.startMinutes ?? 10 * 60,
          endMinutes: selectedExam?.endMinutes ?? 12 * 60,
          room: selectedExam?.room ?? 'Room TBA',
          isCourseTeacher: isCourseTeacher,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(_isEdit ? 'Edit Teacher Duty' : 'Add Teacher Duty'),
          ),
          body: exams.isEmpty || deptTeachers.isEmpty
              ? ErrorState(
                  title: exams.isEmpty
                      ? 'No examinations scheduled'
                      : 'No teachers in $deptCode',
                  message: exams.isEmpty
                      ? 'Add a midterm or final exam before assigning teacher duties.'
                      : 'Add teachers to $deptName first.',
                )
              : Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    padding: AppSpacing.screenPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageBreadcrumbHeader(
                          breadcrumbs: const ['Lab Admin', 'Teacher Duty'],
                          title: _isEdit ? 'Edit Duty' : 'Assign Teacher Duty',
                          subtitle:
                              'Assign invigilation duty in $deptName ($deptCode).',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<String>(
                          key: const Key('duty-form-exam-dropdown'),
                          initialValue: exams.any((e) => e.id == _examId)
                              ? _examId
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Examination',
                            prefixIcon: Icon(Icons.event_note_outlined),
                          ),
                          items: [
                            for (final e in exams)
                              DropdownMenuItem<String>(
                                value: e.id,
                                child: Text(
                                  '${e.courseCode} · ${e.type == ExamType.finalExam ? 'Final' : 'Midterm'} · ${Exam.formatDate(e.date)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          validator: (v) =>
                              v == null ? 'Examination is required' : null,
                          onChanged: (v) => setState(() => _examId = v),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<String>(
                          key: const Key('duty-form-teacher-dropdown'),
                          initialValue:
                              deptTeachers.any(
                                (teacher) => teacher.id == _teacherId,
                              )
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
                          validator: (v) =>
                              v == null ? 'Teacher is required' : null,
                          onChanged: (v) => setState(() => _teacherId = v),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text('Duty role', style: t.labelStrong),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            ChoiceChip(
                              key: const Key('duty-role-invigilator'),
                              label: const Text('Invigilator'),
                              selected: _role == 'invigilator',
                              onSelected: (_) =>
                                  setState(() => _role = 'invigilator'),
                            ),
                            ChoiceChip(
                              key: const Key('duty-role-assistant'),
                              label: const Text('Assistant'),
                              selected: _role == 'assistant',
                              onSelected: (_) =>
                                  setState(() => _role = 'assistant'),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<String>(
                          key: const Key('duty-status-dropdown'),
                          initialValue: DutyProvider.statuses.contains(_status)
                              ? _status
                              : 'assigned',
                          decoration: const InputDecoration(
                            labelText: 'Status',
                            prefixIcon: Icon(Icons.verified_outlined),
                          ),
                          items: [
                            for (final s in DutyProvider.statuses)
                              DropdownMenuItem<String>(
                                value: s,
                                child: Text(
                                  s[0].toUpperCase() + s.substring(1),
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _status = v);
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          key: const Key('duty-note-field'),
                          controller: _note,
                          maxLines: 2,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Note (optional)',
                            hintText: 'e.g. Bring extra attendance sheet',
                            alignLabelWithHint: true,
                            prefixIcon: Icon(Icons.notes_outlined),
                          ),
                        ),
                        if (duplicate) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppBanner.warning(
                            title: 'Already assigned',
                            message:
                                '${selectedTeacher.name} already holds $_role duty for ${selectedExam.courseCode}.',
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        StudentPreviewBox(
                          title: 'How students see this duty entry',
                          child: StudentDutyPreviewCard(duty: previewDuty),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppPrimaryButton(
                          key: const Key('save-duty-button'),
                          label: _isEdit ? 'Save changes' : 'Save duty',
                          icon: Icons.save_outlined,
                          isLoading: _busy,
                          onPressed: duplicate
                              ? null
                              : () {
                                  if (!_formKey.currentState!.validate())
                                    return;
                                  if (selectedExam == null ||
                                      selectedTeacher == null) {
                                    return;
                                  }
                                  _save(
                                    exam: selectedExam,
                                    teacher: selectedTeacher,
                                    courseTitle: selectedCourse?.title ?? '',
                                    isCourseTeacher: isCourseTeacher,
                                  );
                                },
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
