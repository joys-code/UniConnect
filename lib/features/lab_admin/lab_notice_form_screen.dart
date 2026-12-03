import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/page_header.dart';
import '../../data/models/exam.dart';
import '../../data/models/notice.dart';
import '../../data/models/user_role.dart';
import '../../providers/notice_provider.dart';
import '../auth/auth_guard.dart';
import '../student/notices_screen.dart';
import 'lab_student_preview_screen.dart';

/// Lab-admin form to create or edit a department notice board entry,
/// with validation and a live student preview.
class LabNoticeFormScreen extends StatefulWidget {
  const LabNoticeFormScreen({super.key, this.existing});

  final Notice? existing;

  @override
  State<LabNoticeFormScreen> createState() => _LabNoticeFormScreenState();
}

class _LabNoticeFormScreenState extends State<LabNoticeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.existing?.body ?? '',
  );
  late String _category = widget.existing?.category ?? 'general';
  late int? _semester = widget.existing?.semester;
  late String _publishedAt = widget.existing?.publishedAt.isNotEmpty == true
      ? widget.existing!.publishedAt
      : Exam.formatIsoDate(DateTime.now());
  late bool _isPinned = widget.existing?.isPinned ?? false;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final parsed = DateTime.tryParse(_publishedAt) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parsed,
      firstDate: DateTime(parsed.year - 2),
      lastDate: DateTime(parsed.year + 3),
    );
    if (picked == null || !mounted) return;
    setState(() => _publishedAt = Exam.formatIsoDate(picked));
  }

  Future<void> _save({
    required int departmentId,
    required String publisherName,
  }) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => context.read<NoticeProvider>().saveNotice(
        existing: widget.existing,
        departmentId: departmentId,
        title: _title.text,
        body: _body.text,
        category: _category,
        semester: _semester,
        publishedAt: _publishedAt,
        publishedByName: publisherName,
        isPinned: _isPinned,
      ),
      success: _isEdit ? 'Notice updated' : 'Notice published',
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
        final c = AppColors.of(context);
        final t = AppTypography.of(context);
        final deptId = user.departmentId!;
        final dept = user.department;
        final deptCode = dept?.code ?? 'DEPT';
        final deptName = dept?.name ?? 'Assigned Department';

        final wrongDept =
            _isEdit &&
            widget.existing!.departmentId != 0 &&
            widget.existing!.departmentId != deptId;

        if (wrongDept) {
          return Scaffold(
            appBar: AppBar(
              title: Text(_isEdit ? 'Edit Notice' : 'Create Notice'),
            ),
            body: const ErrorState(
              title: 'Access restricted',
              message:
                  'Lab admins can only manage notices in their own department.',
            ),
          );
        }

        final previewNotice = Notice(
          id: 'preview',
          departmentId: deptId,
          title: _title.text.trim().isEmpty
              ? 'Untitled notice'
              : _title.text.trim(),
          body: _body.text.trim(),
          category: _category,
          semester: _semester,
          publishedAt: _publishedAt,
          publishedByName: user.name,
          isPinned: _isPinned,
          departmentName: deptName,
          departmentCode: deptCode,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(_isEdit ? 'Edit Notice' : 'Create Notice'),
          ),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageBreadcrumbHeader(
                    breadcrumbs: const ['Lab Admin', 'Notice Board'],
                    title: _isEdit ? 'Edit Notice' : 'Publish Notice',
                    subtitle: 'Visible to students in $deptName ($deptCode).',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('notice-title-field'),
                    controller: _title,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.sentences,
                    validator: (v) => Validators.required(v, 'Title'),
                    decoration: const InputDecoration(
                      labelText: 'Notice title',
                      hintText: 'e.g. Midterm Exam Schedule Published',
                      prefixIcon: Icon(Icons.campaign_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('notice-body-field'),
                    controller: _body,
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.sentences,
                    validator: (v) => Validators.required(v, 'Notice message'),
                    decoration: const InputDecoration(
                      labelText: 'Message details',
                      hintText: 'Write full details for students...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Category', style: t.labelStrong),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final cat in NoticeProvider.categories)
                        ChoiceChip(
                          key: Key('notice-cat-$cat'),
                          label: Text(cat[0].toUpperCase() + cat.substring(1)),
                          selected: _category == cat,
                          onSelected: (_) => setState(() => _category = cat),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int?>(
                    key: const Key('notice-semester-dropdown'),
                    initialValue: _semester,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Target semester',
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All semesters'),
                      ),
                      for (var s = 1; s <= 8; s++)
                        DropdownMenuItem<int?>(
                          value: s,
                          child: Text('Semester $s'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _semester = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  InkWell(
                    key: const Key('notice-date-picker'),
                    onTap: _pickDate,
                    borderRadius: AppRadii.input,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Publish date',
                        prefixIcon: Icon(Icons.event_outlined),
                      ),
                      child: Text(previewNotice.formattedDate, style: t.body),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: SwitchListTile(
                      key: const Key('notice-pin-switch'),
                      value: _isPinned,
                      onChanged: (v) => setState(() => _isPinned = v),
                      secondary: Icon(
                        _isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        color: _isPinned ? c.warning : c.textMuted,
                      ),
                      title: Text('Pin notice', style: t.bodySemiBold),
                      subtitle: Text(
                        'Highlight important announcements with a pin icon.',
                        style: t.caption,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  StudentPreviewBox(
                    title: 'How students see this notice',
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      child: NoticeListRow(notice: previewNotice),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    key: const Key('save-notice-button'),
                    label: _isEdit ? 'Save changes' : 'Publish notice',
                    icon: Icons.send_outlined,
                    isLoading: _busy,
                    onPressed: () =>
                        _save(departmentId: deptId, publisherName: user.name),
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
