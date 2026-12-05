import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../ui/common.dart';
import '../mail/outlook_page.dart';
import 'alert_notification_settings.dart';
import 'student_login_page.dart';
import 'student_service_page.dart';

class StudentHub extends StatefulWidget {
  const StudentHub({super.key, required this.portal, this.onSignOut});

  final StudentPortal portal;
  final Future<void> Function()? onSignOut;

  @override
  State<StudentHub> createState() => _StudentHubState();
}

class _StudentHubState extends State<StudentHub> {
  bool restoring = true;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      await widget.portal.restore();
      if (widget.portal.authenticated) {
        await widget.portal.alerts();
      }
    } catch (_) {
      /* Individual services expose errors with retry. */
    }
    if (mounted) setState(() => restoring = false);
  }

  Future<void> login() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StudentLoginPage(portal: widget.portal),
      ),
    );
    if (mounted) {
      setState(() {});
      restore();
    }
  }

  Future<void> signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out of UCT?'),
        content: const Text(
          'This clears the UCT session and personal information from this app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await (widget.onSignOut?.call() ?? widget.portal.signOut());
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.portal,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('My UCT'),
        actions: [
          if (widget.portal.authenticated)
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: signOut,
            ),
        ],
      ),
      body: PageBody(
        children: [
          Text(
            widget.portal.authenticated
                ? 'Your student services.'
                : 'Your UCT, connected.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          if (restoring) const LinearProgressIndicator(),
          if (!widget.portal.authenticated) ...[
            const Notice(
              'Sign in with your UCT Microsoft account to access alerts, course results, your fee account and personal timetable.',
            ),
            FilledButton.icon(
              onPressed: login,
              icon: const Icon(Icons.login),
              label: const Text('Sign in with UCT'),
            ),
          ] else ...[
            Notice(
              widget.portal.displayName?.isNotEmpty == true
                  ? 'Signed in as ${widget.portal.displayName}. Personal responses stay in memory.'
                  : 'Connected to your UCT account. Personal responses stay in memory.',
            ),
            AlertNotificationSettings(portal: widget.portal),
            Card(
              child: ListTile(
                leading: const Icon(Icons.mail_outline),
                title: const Text('Outlook'),
                subtitle: const Text('Your UCT inbox, folders & search'),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OutlookPage(portal: widget.portal),
                  ),
                ),
              ),
            ),
            ...StudentArea.values.map(
              (area) => Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  leading: Icon(area.icon),
                  title: Text(
                    area.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle:
                      area == StudentArea.alerts &&
                          widget.portal.unreadAlerts != null
                      ? Text('${widget.portal.unreadAlerts} unread')
                      : null,
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          StudentServicePage(portal: widget.portal, area: area),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
