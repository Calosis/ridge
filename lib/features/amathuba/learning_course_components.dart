import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

const coursePagePadding = EdgeInsets.fromLTRB(20, 24, 20, 36);

Color courseCoverColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? context.rc.sunk
    : RidgeColors.peakNavy;

bool learningMatches(String query, Iterable<String> fields) {
  final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final text = fields.join(' ').toLowerCase();
  return terms.every(text.contains);
}

class CourseSearch extends StatefulWidget {
  const CourseSearch(
    this.hint, {
    super.key,
    required this.query,
    required this.onChanged,
    this.autofocus = false,
  });

  final String hint;
  final String query;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  State<CourseSearch> createState() => _CourseSearchState();
}

class _CourseSearchState extends State<CourseSearch> {
  late final controller = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(covariant CourseSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query && controller.text != widget.query) {
      controller.text = widget.query;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: widget.autofocus,
    textInputAction: TextInputAction.search,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      hintText: widget.hint,
      prefixIcon: const Icon(Icons.search, size: 20),
      suffixIcon: widget.query.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              onPressed: () {
                controller.clear();
                widget.onChanged('');
              },
              icon: const Icon(Icons.close, size: 18),
            ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
  );
}

class CourseToolHeading extends StatefulWidget {
  const CourseToolHeading(
    this.title, {
    super.key,
    this.searchHint,
    this.query = '',
    this.onSearch,
  });

  final String title;
  final String query;
  final String? searchHint;
  final ValueChanged<String>? onSearch;

  @override
  State<CourseToolHeading> createState() => _CourseToolHeadingState();
}

class _CourseToolHeadingState extends State<CourseToolHeading> {
  bool searchOpen = false;

  @override
  Widget build(BuildContext context) {
    final showSearch = widget.onSearch != null;
    final expanded = showSearch && (searchOpen || widget.query.isNotEmpty);
    final colors = context.rc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    style: RidgeType.display(34, color: colors.ink),
                  ),
                ),
              ),
              if (showSearch)
                IconButton.filledTonal(
                  tooltip: expanded ? 'Close search' : widget.searchHint,
                  style: IconButton.styleFrom(
                    backgroundColor: colors.sunk,
                    foregroundColor: colors.ink,
                  ),
                  icon: Icon(expanded ? Icons.close : Icons.search, size: 21),
                  onPressed: () {
                    setState(() => searchOpen = !expanded);
                    if (expanded) {
                      FocusScope.of(context).unfocus();
                      if (widget.query.isNotEmpty) widget.onSearch!('');
                    }
                  },
                ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            CourseSearch(
              widget.searchHint!,
              query: widget.query,
              onChanged: widget.onSearch!,
              autofocus: searchOpen,
            ),
          ],
        ],
      ),
    );
  }
}

class CourseDetailHeader extends StatelessWidget {
  const CourseDetailHeader({
    super.key,
    required this.title,
    required this.contextLabel,
    required this.icon,
    required this.accent,
    this.body,
  });

  final String title;
  final String contextLabel;
  final IconData icon;
  final Color accent;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final colors = context.rc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: Color.alphaBlend(
            accent.withValues(alpha: .10),
            colors.surface,
          ),
          shape: ridgeShape(
            20,
            side: BorderSide(color: accent.withValues(alpha: .24)),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CourseMeta(contextLabel, icon: icon, color: colors.ink2),
              const SizedBox(height: 9),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: RidgeType.display(32, color: colors.ink),
                ),
              ),
              if (body != null) ...[const SizedBox(height: 13), body!],
            ],
          ),
        ),
      ),
    );
  }
}

class CourseHeading extends StatelessWidget {
  const CourseHeading(this.title, {super.key, this.detail, this.size = 29});

  final String title;
  final String? detail;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: RidgeType.display(size, color: context.rc.ink),
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!, style: TextStyle(color: context.rc.ink2)),
        ],
      ],
    ),
  );
}

class CourseSection extends StatelessWidget {
  const CourseSection(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: context.rc.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (count != null)
          Text('$count', style: RidgeType.mono(color: context.rc.ink2)),
      ],
    ),
  );
}

class CourseSurface extends StatelessWidget {
  const CourseSurface({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Material(
    color: context.rc.surface,
    shape: ridgeShape(16, side: BorderSide(color: context.rc.line)),
    clipBehavior: Clip.antiAlias,
    child: padding == null ? child : Padding(padding: padding!, child: child),
  );
}

class CourseRuleList extends StatelessWidget {
  const CourseRuleList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Column(
      children: [
        const Divider(),
        for (final row in rows) ...[row, const Divider()],
      ],
    ),
  );
}

class CourseListRow extends StatelessWidget {
  const CourseListRow({
    super.key,
    required this.title,
    this.eyebrow,
    this.details = const [],
    this.leading,
    this.trailing,
    this.onTap,
  });

  final String title;
  final Widget? eyebrow;
  final Widget? leading;
  final Widget? trailing;
  final List<Widget> details;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null) ...[eyebrow!, const SizedBox(height: 3)],
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.28,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    ...details,
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, size: 18, color: context.rc.ink2),
            ],
          ],
        ),
      ),
    ),
  );
}

class CourseMeta extends StatelessWidget {
  const CourseMeta(
    this.text, {
    super.key,
    this.icon,
    this.maxLines,
    this.color,
  });

  final String text;
  final IconData? icon;
  final int? maxLines;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.rc.ink2;
    final label = Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(color: ink, fontSize: 13, height: 1.35),
    );
    if (icon == null) return label;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, right: 5),
          child: Icon(icon, size: 15, color: ink),
        ),
        Flexible(child: label),
      ],
    );
  }
}

class CourseNotice extends StatelessWidget {
  const CourseNotice(this.message, {super.key, this.icon = Icons.info_outline});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: context.rc.sunk,
        shape: ridgeShape(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: CourseMeta(message, icon: icon, color: context.rc.ink),
      ),
    ),
  );
}

class CourseEmpty extends StatelessWidget {
  const CourseEmpty(this.title, this.message, {super.key, required this.icon});

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: CourseSurface(
      child: CourseListRow(
        leading: RidgeGlyph(icon, color: context.rc.ink2),
        title: title,
        details: [CourseMeta(message)],
      ),
    ),
  );
}
