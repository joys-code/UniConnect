import 'package:material_ui/material_ui.dart';

import '../theme/app_typography.dart';

/// Standard search input field using 12dp border radius and vector icons.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.initialValue = '',
    this.controller,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final String initialValue;
  final TextEditingController? controller;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    setState(() {});
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      style: t.body,
      onChanged: (value) {
        setState(() {});
        widget.onChanged(value);
      },
      onSubmitted: widget.onSubmitted,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: _clear,
              ),
      ),
    );
  }
}
