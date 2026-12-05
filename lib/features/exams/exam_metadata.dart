import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

class ExamPaperLabel extends StatelessWidget {
  const ExamPaperLabel({super.key, required this.paper});

  final String paper;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: c.sunk.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ExamMeta(
        icon: Icons.description_outlined,
        text: paper,
        color: c.ink,
        iconColor: c.ink2,
        weight: FontWeight.w700,
        fontSize: 14,
      ),
    );
  }
}

class ExamMeta extends StatelessWidget {
  const ExamMeta({
    super.key,
    required this.icon,
    required this.text,
    this.color,
    this.iconColor,
    this.weight,
    this.fontSize = 11.5,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final Color? iconColor;
  final FontWeight? weight;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: iconColor ?? color ?? context.rc.ink2),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            height: 1.4,
            fontWeight: weight,
            color: color ?? context.rc.ink2,
          ),
        ),
      ),
    ],
  );
}
