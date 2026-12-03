import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Renders [text] with case-insensitive matches of [query] highlighted using
/// the central Deep Teal subtle tint. When [matchCompactCode] is true, ignores
/// spaces/hyphens/underscores in [query] so queries like `psy112` highlight
/// `PSY 112`.
class HighlightedText extends StatelessWidget {
  const HighlightedText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.highlightStyle,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.matchCompactCode = false,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow overflow;
  final bool matchCompactCode;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final trimmed = query.trim();
    if (trimmed.isEmpty || text.isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final hiStyle =
        highlightStyle ??
        baseStyle.copyWith(
          color: c.primaryDark,
          backgroundColor: c.primarySubtle,
          fontWeight: FontWeight.w700,
        );

    final ranges = _findMatchRanges(text, trimmed, matchCompactCode);
    if (ranges.isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final (start, end) in ranges) {
      if (start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, start)));
      }
      spans.add(TextSpan(text: text.substring(start, end), style: hiStyle));
      cursor = end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  static List<(int, int)> _findMatchRanges(
    String text,
    String query,
    bool matchCompactCode,
  ) {
    final direct = _directRanges(text, query);
    if (direct.isNotEmpty || !matchCompactCode) return direct;

    // Map each alphanumeric character back to its original string index.
    final compactChars = <String>[];
    final origIndexes = <int>[];
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (!RegExp(r'[\s_-]').hasMatch(ch)) {
        compactChars.add(ch.toUpperCase());
        origIndexes.add(i);
      }
    }
    final compactText = compactChars.join();
    final compactQuery = query.toUpperCase().replaceAll(RegExp(r'[\s_-]+'), '');
    if (compactQuery.isEmpty) return const [];

    final ranges = <(int, int)>[];
    var searchFrom = 0;
    while (true) {
      final idx = compactText.indexOf(compactQuery, searchFrom);
      if (idx < 0) break;
      final origStart = origIndexes[idx];
      final origEnd = origIndexes[idx + compactQuery.length - 1] + 1;
      ranges.add((origStart, origEnd));
      searchFrom = idx + compactQuery.length;
    }
    return ranges;
  }

  static List<(int, int)> _directRanges(String text, String query) {
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final ranges = <(int, int)>[];
    var searchFrom = 0;
    while (true) {
      final idx = lowerText.indexOf(lowerQuery, searchFrom);
      if (idx < 0) break;
      ranges.add((idx, idx + lowerQuery.length));
      searchFrom = idx + lowerQuery.length;
    }
    return ranges;
  }
}
