import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/search_field.dart';
import '../../data/models/department.dart';

/// Opens a searchable list of departments (grouped by faculty) and
/// returns the one tapped, or null. Works the same for 1 or 34+
/// departments.
Future<Department?> pickDepartment(
  BuildContext context,
  List<Department> departments, {
  Department? selected,
  String title = 'Choose your department',
}) {
  return showModalBottomSheet<Department>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (context, scroll) => _DepartmentList(
        departments: departments,
        selected: selected,
        title: title,
        scroll: scroll,
      ),
    ),
  );
}

class _DepartmentList extends StatefulWidget {
  const _DepartmentList({
    required this.departments,
    required this.selected,
    required this.title,
    required this.scroll,
  });

  final List<Department> departments;
  final Department? selected;
  final String title;
  final ScrollController scroll;

  @override
  State<_DepartmentList> createState() => _DepartmentListState();
}

class _DepartmentListState extends State<_DepartmentList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final list = widget.departments.where((d) => d.matches(_query)).toList()
      ..sort((a, b) {
        final f = a.faculty.compareTo(b.faculty);
        return f != 0 ? f : a.name.compareTo(b.name);
      });
    final rows = <Widget>[];
    String? faculty;
    for (final d in list) {
      if (d.faculty != faculty) {
        faculty = d.faculty;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Text(
              faculty.isEmpty ? 'Other' : faculty,
              style: t.labelStrong,
            ),
          ),
        );
      }
      final isSelected = d.id == widget.selected?.id;
      rows.add(
        ListTile(
          leading: DepartmentBadge(code: d.code),
          title: Text(d.name, style: t.bodyMedium),
          trailing: isSelected
              ? Icon(Icons.check_circle_rounded, color: c.primary)
              : null,
          selected: isSelected,
          onTap: () => Navigator.pop(context, d),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Text(widget.title, style: t.pageTitle),
        ),
        Padding(
          padding: AppSpacing.screenHorizontal,
          child: SearchField(
            autofocus: widget.departments.length > 8,
            hint: 'Search department, code or faculty',
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching department',
                  message: 'Try another department code, name, or faculty.',
                )
              : ListView(
                  controller: widget.scroll,
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  children: rows,
                ),
        ),
      ],
    );
  }
}

/// The department code in a rounded 12dp tile with subtle border.
class DepartmentBadge extends StatelessWidget {
  const DepartmentBadge({super.key, required this.code, this.size = 44});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.primarySubtle,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.primaryBorder, width: AppBorders.width),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Text(
            code,
            style: t.labelStrong.copyWith(color: c.primaryDark),
          ),
        ),
      ),
    );
  }
}

/// A form field that shows the chosen department and opens the picker.
class DepartmentPickerField extends FormField<Department> {
  DepartmentPickerField({
    super.key,
    required List<Department> departments,
    required Department? value,
    required ValueChanged<Department> onChanged,
    String label = 'Department',
    bool required = true,
  }) : super(
         initialValue: value,
         validator: (v) =>
             required && v == null ? 'Choose your department' : null,
         builder: (state) {
           final current = state.value;
           final t = AppTypography.of(state.context);
           return InkWell(
             borderRadius: AppRadii.input,
             onTap: () async {
               final d = await pickDepartment(
                 state.context,
                 departments,
                 selected: current,
               );
               if (d != null) {
                 state.didChange(d);
                 onChanged(d);
               }
             },
             child: InputDecorator(
               isEmpty: current == null,
               decoration: InputDecoration(
                 labelText: label,
                 errorText: state.errorText,
                 prefixIcon: const Icon(Icons.apartment_rounded),
                 suffixIcon: const Icon(Icons.unfold_more_rounded),
               ),
               child: current == null
                   ? null
                   : Text(
                       current.name,
                       overflow: TextOverflow.ellipsis,
                       style: t.body,
                     ),
             ),
           );
         },
       );
}
