import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/status/status_alert.dart';
import '../../data/status/uct_service.dart';
import '../../theme/ridge_theme.dart';

typedef StatusLook = ({IconData icon, RidgeHue hue});

/// The mark and the hue of a service, the same as in the Hub.
StatusLook serviceLook(UctService service) => switch (service) {
  UctService.amathuba => _look(
    PhosphorIconsDuotone.graduationCap,
    RidgeHue.erica,
  ),
  UctService.mail || UctService.microsoft => _look(
    PhosphorIconsDuotone.envelopeSimple,
    RidgeHue.atlantic,
  ),
  UctService.mobile => _look(
    PhosphorIconsDuotone.calendarBlank,
    RidgeHue.atlantic,
  ),
  UctService.exams => _look(PhosphorIconsDuotone.exam, RidgeHue.protea),
  UctService.library => _look(PhosphorIconsDuotone.books, RidgeHue.disa),
  UctService.website => _look(
    PhosphorIconsDuotone.globeSimple,
    RidgeHue.fynbos,
  ),
  UctService.wifi ||
  UctService.network => _look(PhosphorIconsDuotone.wifiHigh, RidgeHue.atlantic),
  UctService.peopleSoft => _look(
    PhosphorIconsDuotone.identificationBadge,
    RidgeHue.fynbos,
  ),
  UctService.booking => _look(
    PhosphorIconsDuotone.calendarCheck,
    RidgeHue.atlantic,
  ),
  UctService.printing => _look(PhosphorIconsDuotone.printer, RidgeHue.kelp),
  UctService.card => _look(
    PhosphorIconsDuotone.identificationCard,
    RidgeHue.atlantic,
  ),
  UctService.account => _look(PhosphorIconsDuotone.password, RidgeHue.erica),
};

StatusLook alertLook(StatusAlert alert) => switch (alert.kind) {
  AlertKind.maintenance => _look(PhosphorIconsDuotone.wrench, RidgeHue.restio),
  _ => switch (alert.services) {
    [final first, ...] => serviceLook(first),
    _ => _look(PhosphorIconsDuotone.megaphoneSimple, RidgeHue.kelp),
  },
};

StatusLook _look(IconData icon, RidgeHue hue) => (icon: icon, hue: hue);
