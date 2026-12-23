import 'package:material_ui/material_ui.dart';

import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../personal/personal_look.dart';
import 'schedule_agenda.dart';

/// The pigment of an event: its course's, or the one the student picked.
RidgePaint eventPaint(BuildContext context, StudentEvent event) =>
    event is OwnEvent
    ? personalPaint(context, event.item)
    : context.rc.coursePaint(eventPigment(event));
