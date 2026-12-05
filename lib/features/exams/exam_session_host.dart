import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../api/exams/exam_web_session.dart';
import '../../data/exams/exam_sync.dart';

/// Keep the background reader attached on mobile even when Exams is closed.
class ExamSessionHost extends StatelessWidget {
  const ExamSessionHost({super.key, required this.sync, required this.child});

  final ExamSync sync;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) => Stack(
      children: [
        if (sync.session case final WebExamSession reader)
          Positioned.fill(
            child: Offstage(
              child: WebViewWidget(
                key: ObjectKey(reader),
                controller: reader.controller,
              ),
            ),
          ),
        child,
      ],
    ),
  );
}
