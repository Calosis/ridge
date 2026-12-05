import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../services/service_pages.dart';
import '../student/alert_notification_settings.dart';
import '../student/student_hub.dart';
import '../student/student_login_page.dart';
import 'reminders_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({
    super.key,
    required this.store,
    required this.onPins,
    this.reminders,
  });

  final CampusStore store;
  final VoidCallback onPins;
  final CalendarReminders? reminders;

  static const _projectUrl = 'https://github.com/Calosis/ridge';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, store.studentPortal, store.security]),
    builder: (context, _) {
      final c = context.rc;
      final portal = store.studentPortal;
      return RidgePage(
        title: 'You',
        animateContent: false,
        children: [
          RidgeEntrance(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(
                shape: ridgeShape(26),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: Theme.of(context).brightness == Brightness.dark
                      ? const [
                          Color(0xFF233946),
                          Color(0xFF2F4854),
                          Color(0xFF42606A),
                        ]
                      : const [
                          RidgeColors.peakNavy,
                          Color(0xFF173F6A),
                          Color(0xFF2B5D8F),
                        ],
                ),
              ),
              child: Stack(
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 65,
                    child: Opacity(
                      opacity: .25,
                      child: RidgeLine(color: RidgeColors.cream),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: RidgeColors.cream,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                portal.displayName?.substring(0, 1) ?? 'U',
                                style: const TextStyle(
                                  fontSize: 20,
                                  color: RidgeColors.peakNavy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    portal.displayName ?? 'Welcome, visitor.',
                                    style: RidgeType.display(
                                      24,
                                      color: RidgeColors.cream,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    portal.authenticated
                                        ? 'Your UCT account'
                                        : 'University of Cape Town',
                                    style: TextStyle(
                                      color: RidgeColors.cream.withValues(
                                        alpha: .75,
                                      ),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        Text(
                          portal.authenticated
                              ? 'Connected to UCT'
                              : 'A place for your campus day.',
                          style: const TextStyle(
                            color: RidgeColors.cream,
                            fontFamily: 'GeistMono',
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const RidgeSection('Appearance'),
          RidgeCard(
            child: Column(
              children: [
                RidgeSegment(
                  value: store.themeMode,
                  values: const {
                    ThemeMode.system: 'System',
                    ThemeMode.light: 'Day',
                    ThemeMode.dark: 'Night',
                  },
                  onChanged: store.setTheme,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Icon(
                      PhosphorIconsDuotone.sunHorizon,
                      color: c.amber,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Campus Light',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Today’s sky follows the time in Cape Town',
                            style: TextStyle(fontSize: 12.5, color: c.ink2),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: store.campusLight,
                      onChanged: store.setCampusLight,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const RidgeSection('Preferences'),
          RidgeGroup(
            children: [
              RidgeRow(
                title: 'Notifications',
                subtitle: 'Your UCT alerts',
                icon: PhosphorIconsDuotone.bell,
                color: c.protea,
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      child: portal.authenticated
                          ? AlertNotificationSettings(portal: portal)
                          : const RidgeNote(
                              'Sign in with UCT to manage alert notifications.',
                            ),
                    ),
                  ),
                ),
              ),
              RidgeRow(
                title: 'Distances',
                subtitle: 'For campus directions',
                icon: PhosphorIconsDuotone.ruler,
                color: c.kelp,
                trailing: SizedBox(
                  width: 108,
                  child: RidgeSegment(
                    value: store.miles,
                    values: const {false: 'km', true: 'mi'},
                    onChanged: store.setMiles,
                  ),
                ),
              ),
              if (reminders != null && portal.authenticated)
                RidgeRow(
                  title: 'Calendar reminders',
                  subtitle: 'Choose a reminder for each UCT calendar',
                  icon: PhosphorIconsDuotone.calendarCheck,
                  color: c.atlantic,
                  onTap: () =>
                      ridgePush(context, RemindersPage(reminders: reminders!)),
                ),
              RidgeRow(
                title: 'Hub pins',
                subtitle: store.hubPins.join(', '),
                icon: PhosphorIconsDuotone.squaresFour,
                color: c.atlantic,
                onTap: onPins,
              ),
            ],
          ),
          if (portal.authenticated && store.security.available) ...[
            const RidgeSection('Security'),
            RidgeGroup(
              children: [
                RidgeRow(
                  title: 'Biometric unlock',
                  subtitle: 'Protect your personal UCT services',
                  icon: PhosphorIconsDuotone.fingerprint,
                  color: c.erica,
                  trailing: Switch(
                    value: store.security.enabled,
                    onChanged: (value) async {
                      if (value) {
                        await store.security.enable();
                      } else {
                        await store.security.disable();
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
          const RidgeSection('UCT services'),
          RidgeGroup(
            children: [
              RidgeRow(
                title: 'All UCT services',
                subtitle: 'Live menu, guides and service applications',
                icon: PhosphorIconsDuotone.squaresFour,
                color: c.atlantic,
                onTap: () =>
                    ridgePush(context, ServiceDirectoryPage(store: store)),
              ),
              RidgeRow(
                title: 'Refresh university content',
                subtitle: 'Updates services, guides and campus places',
                icon: PhosphorIconsDuotone.arrowsClockwise,
                color: c.fynbos,
                onTap: () => store.content.refresh(force: true),
              ),
              RidgeRow(
                title: 'Guest & prospective students',
                subtitle: 'Choose the university’s public profile',
                icon: PhosphorIconsDuotone.users,
                color: c.erica,
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (sheet) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final profile in [
                          ('13307', '11769', 'Student / Staff'),
                          ('349', '309', 'Guest'),
                          ('7608', '6909', 'Prospective student'),
                        ])
                          ListTile(
                            title: Text(profile.$3),
                            onTap: () async {
                              Navigator.pop(sheet);
                              await store.preferences.setString(
                                'publicProfile',
                                profile.$1,
                              );
                              if (context.mounted) {
                                await openServiceLink(
                                  context,
                                  store,
                                  'https://uct.ombiel.co.uk/campusm/home#select-profile/${profile.$2}',
                                  title: profile.$3,
                                );
                              }
                              await store.content.refresh(
                                force: true,
                                profileId: profile.$1,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const RidgeSection('Your account'),
          RidgeGroup(
            children: [
              RidgeRow(
                title: 'Terms of use',
                icon: PhosphorIconsDuotone.fileText,
                color: c.atlantic,
                onTap: () => openServiceLink(
                  context,
                  store,
                  '$portalWebsite#terms-of-use',
                  title: 'Terms of use',
                ),
              ),
              RidgeRow(
                title: 'Privacy policy',
                icon: PhosphorIconsDuotone.shieldCheck,
                color: c.kelp,
                onTap: () => openServiceLink(
                  context,
                  store,
                  '$portalWebsite#privacy-policy',
                  title: 'Privacy policy',
                ),
              ),
              RidgeRow(
                title: 'Feedback & suggestions',
                subtitle: 'Rate the service, report a problem or share an idea',
                icon: PhosphorIconsDuotone.chatCircleDots,
                color: c.protea,
                onTap: () => openServiceLink(
                  context,
                  store,
                  '$portalWebsite#feedback',
                  title: 'Feedback',
                ),
              ),
              RidgeRow(
                title: 'Share Ridge',
                icon: PhosphorIconsDuotone.shareNetwork,
                color: c.atlantic,
                onTap: () async {
                  try {
                    await const MethodChannel('ridge/session')
                        .invokeMethod<void>(
                          'shareRidge',
                          'Ridge — your UCT campus companion. $_projectUrl',
                        );
                  } on MissingPluginException {
                    if (context.mounted) {
                      await openServiceLink(
                        context,
                        store,
                        _projectUrl,
                        title: 'Ridge',
                      );
                    }
                  }
                },
              ),
              RidgeRow(
                title: portal.authenticated
                    ? 'Student services'
                    : 'Sign in with UCT',
                subtitle: portal.authenticated
                    ? 'Manage your connected account'
                    : 'Results, mail, timetable and notices',
                icon: PhosphorIconsDuotone.identificationCard,
                color: c.erica,
                onTap: () => ridgePush(
                  context,
                  portal.authenticated
                      ? StudentHub(portal: portal, onSignOut: store.signOut)
                      : StudentLoginPage(portal: portal),
                ),
              ),
              if (portal.authenticated)
                RidgeRow(
                  title: 'Sign out',
                  subtitle: 'Clear your UCT session on this device',
                  icon: PhosphorIconsDuotone.signOut,
                  color: c.signal,
                  onTap: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Sign out of UCT?'),
                        content: const Text(
                          'This clears your session and personal information from this app.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Sign out'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) await store.signOut();
                  },
                ),
            ],
          ),
          const RidgeSection('About'),
          RidgeGroup(
            children: [
              RidgeRow(
                title: 'About Ridge',
                subtitle: 'An independent Flutter rebuild',
                icon: PhosphorIconsDuotone.info,
                color: c.restio,
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'Ridge',
                  applicationVersion: '1.0 · Ridge',
                  children: [
                    const Text(
                      'A campus companion built around your day. Timetables and directory data are available offline. Personal services connect through your UCT account. This is an independent client.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}
