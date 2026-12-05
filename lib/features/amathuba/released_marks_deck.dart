import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/learning_api.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

class ReleasedMarksDeck extends StatefulWidget {
  const ReleasedMarksDeck({
    super.key,
    required this.cards,
    required this.onOpen,
  });

  final List<Widget> cards;
  final ValueChanged<int> onOpen;

  @override
  State<ReleasedMarksDeck> createState() => _ReleasedMarksDeckState();
}

class _ReleasedMarksDeckState extends State<ReleasedMarksDeck> {
  static const _cardPadding = EdgeInsets.only(bottom: 10);

  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _move(int index) {
    if (context.reduceMotion) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: RidgeMotion.emphasized,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final reduceMotion = context.reduceMotion;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: Stack(
            fit: StackFit.passthrough,
            alignment: Alignment.topCenter,
            children: [
              // Reserve enough space for the tallest card at this text scale.
              for (final card in widget.cards)
                Visibility(
                  visible: false,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Padding(
                    padding: _cardPadding,
                    child: RidgeCard(child: card),
                  ),
                ),
              Positioned(
                left: 30,
                right: 30,
                bottom: 3,
                height: 23,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: Color.alphaBlend(
                      c.erica.withValues(alpha: .10),
                      c.sunk,
                    ),
                    shape: ridgeShape(16, side: BorderSide(color: c.line)),
                  ),
                ),
              ),
              Positioned.fill(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: widget.cards.length,
                  onPageChanged: (index) {
                    setState(() => _index = index);
                    HapticFeedback.selectionClick();
                  },
                  itemBuilder: (context, index) {
                    final card = Padding(
                      padding: _cardPadding,
                      child: RidgeCard(
                        onTap: index == _index
                            ? () => widget.onOpen(index)
                            : () => _move(index),
                        child: widget.cards[index],
                      ),
                    );
                    if (reduceMotion) return card;
                    return AnimatedBuilder(
                      animation: _pages,
                      child: card,
                      builder: (context, child) {
                        final page =
                            _pages.hasClients &&
                                _pages.position.hasContentDimensions
                            ? _pages.page ?? _index.toDouble()
                            : _index.toDouble();
                        final distance = (page - index).abs().clamp(0.0, 1.0);
                        return Transform.translate(
                          offset: Offset(0, 5 * distance),
                          child: Transform.scale(
                            scale: 1 - .06 * distance,
                            child: child,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Newer mark',
              onPressed: _index == 0 ? null : () => _move(_index - 1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Semantics(
              label: 'Mark ${_index + 1} of ${widget.cards.length}',
              liveRegion: true,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < widget.cards.length; i++)
                      AnimatedContainer(
                        duration: reduceMotion
                            ? Duration.zero
                            : RidgeMotion.quick,
                        curve: RidgeMotion.curve,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: _index == i ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: _index == i ? c.erica : c.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Older mark',
              onPressed: _index == widget.cards.length - 1
                  ? null
                  : () => _move(_index + 1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

class ReleasedMarkContent extends StatelessWidget {
  const ReleasedMarkContent({
    super.key,
    required this.label,
    required this.status,
    this.course,
    this.courseCode,
    this.courseYear,
    this.date,
    this.grade,
    this.feedback,
  });

  final String label;
  final String status;
  final String? course;
  final String? courseCode;
  final String? courseYear;
  final String? date;
  final String? feedback;
  final AmathubaGrade? grade;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final mark = grade;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(PhosphorIconsRegular.sealCheck, size: 22, color: c.erica),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label, style: TextStyle(fontSize: 12, color: c.ink2)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (mark == null)
          Text(status, style: TextStyle(fontSize: 14, color: c.ink2))
        else ...[
          Text(mark.value, style: RidgeType.display(34, color: c.ink)),
          const SizedBox(height: 8),
          Text(mark.name, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
        if (course case final name? when name.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                if (courseCode case final code?)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: ShapeDecoration(
                      color: c.course(code).withValues(alpha: .12),
                      shape: ridgeShape(8),
                    ),
                    child: Text(
                      courseYear == null ? code : '$code · $courseYear',
                      style: RidgeType.mono(
                        size: 11,
                        color: c.ink2,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        if (feedback case final text? when text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: c.ink2),
            ),
          ),
        if (date case final released?)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              released,
              style: TextStyle(fontSize: 11, color: c.ink3),
            ),
          ),
      ],
    );
  }
}
