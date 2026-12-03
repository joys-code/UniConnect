import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/page_header.dart';
import '../../../data/models/department.dart';
import '../../../data/models/user_role.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/auth_provider.dart';
import '../../auth/auth_guard.dart';

/// Central-admin form to create or edit a university department with validation.
class AdminDepartmentFormScreen extends StatefulWidget {
  const AdminDepartmentFormScreen({
    super.key,
    this.existing,
    this.existingFaculties = const [],
  });

  final Department? existing;
  final List<String> existingFaculties;

  @override
  State<AdminDepartmentFormScreen> createState() =>
      _AdminDepartmentFormScreenState();
}

class _AdminDepartmentFormScreenState extends State<AdminDepartmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _code = TextEditingController(
    text: widget.existing?.code ?? '',
  );
  late final TextEditingController _faculty = TextEditingController(
    text: widget.existing?.faculty ?? '',
  );
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _faculty.dispose();
    super.dispose();
  }

  String? _validateCode(String? v) {
    final req = Validators.required(v, 'Department code');
    if (req != null) return req;
    final clean = v!.trim().toUpperCase().replaceAll(' ', '');
    if (!RegExp(r'^[A-Z0-9&-]{2,10}$').hasMatch(clean)) {
      return 'Use 2–10 letters or numbers (e.g. CSE)';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final api = context.read<EduTrackApi>();
    final auth = context.read<AuthProvider>();
    final ok = await runWithFeedback(context, () async {
      await api.saveDepartment(
        id: widget.existing?.id,
        code: _code.text,
        name: _name.text,
        faculty: _faculty.text,
      );
      await auth.refreshStatus();
    }, success: _isEdit ? 'Department updated' : 'Department added');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SystemRoleGuard(
      role: SystemRole.centralAdmin,
      builder: (context, _) {
        final t = AppTypography.of(context);
        return Scaffold(
          appBar: AppBar(
            title: Text(_isEdit ? 'Edit Department' : 'Add Department'),
          ),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageBreadcrumbHeader(
                    breadcrumbs: const ['Admin', 'Departments'],
                    title: _isEdit ? 'Edit Department' : 'Add Department',
                    subtitle: _isEdit
                        ? 'Update the name, short code, or faculty for ${widget.existing!.code}.'
                        : 'Create an academic department before assigning its lab admin.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    key: const Key('dept-name-field'),
                    controller: _name,
                    autofocus: !_isEdit,
                    style: t.body,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => Validators.required(v, 'Department name'),
                    decoration: const InputDecoration(
                      labelText: 'Department name',
                      hintText: 'e.g. Department of Computer Science',
                      prefixIcon: Icon(Icons.apartment_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('dept-code-field'),
                    controller: _code,
                    style: t.body,
                    textCapitalization: TextCapitalization.characters,
                    validator: _validateCode,
                    decoration: const InputDecoration(
                      labelText: 'Short code',
                      hintText: 'e.g. CSE',
                      prefixIcon: Icon(Icons.tag_rounded),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    key: const Key('dept-faculty-field'),
                    controller: _faculty,
                    style: t.body,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Faculty (optional)',
                      hintText: 'e.g. Faculty of Engineering',
                      prefixIcon: Icon(Icons.account_balance_outlined),
                    ),
                  ),
                  if (widget.existingFaculties.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text('Existing faculties', style: t.label),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final f in widget.existingFaculties)
                          ChoiceChip(
                            label: Text(f),
                            selected:
                                _faculty.text.trim().toLowerCase() ==
                                f.toLowerCase(),
                            onSelected: (_) =>
                                setState(() => _faculty.text = f),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    key: const Key('save-department-button'),
                    label: _isEdit ? 'Save changes' : 'Add department',
                    icon: Icons.save_outlined,
                    isLoading: _busy,
                    onPressed: _save,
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
