import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../student/student_login_page.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.store, required this.onFinish});

  final CampusStore store;
  final VoidCallback onFinish;

  Future<void> signIn(BuildContext context) async {
    final ok = await ridgePush<bool>(
      context,
      StudentLoginPage(portal: store.studentPortal),
    );
    if (ok == true) {
      await store.completeWelcome();
      onFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ClockScope.now(context);
    final landscapeInk = Theme.of(context).brightness == Brightness.dark
        ? context.rc.ink
        : RidgeColors.peakNavy;
    final hello = now.hour < 12
        ? 'Morning'
        : now.hour < 17
        ? 'Afternoon'
        : 'Evening';
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CampusLandscape(
                  date: DateTime.utc(now.year, now.month, now.day, 6, 20),
                  welcome: true,
                  height: box.maxHeight * .61,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 58, 28, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RidgeEntrance(
                            child: Text(
                              'University of Cape Town',
                              style: TextStyle(
                                fontSize: 14,
                                color: landscapeInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          RidgeEntrance(
                            order: 2,
                            child: Text(
                              '$hello,\nUpper Campus.',
                              style: RidgeType.display(46, color: landscapeInk),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        RidgeEntrance(
                          order: 3,
                          child: Text(
                            'Your classes, the Jammie, your results and every campus service, arranged around your day.',
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.6,
                              color: context.rc.ink2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        RidgeEntrance(
                          order: 4,
                          child: RidgeButton(
                            label: 'Sign in with UCT',
                            onPressed: () => signIn(context),
                          ),
                        ),
                        const SizedBox(height: 10),
                        RidgeEntrance(
                          order: 5,
                          child: TextButton(
                            onPressed: () async {
                              await store.completeWelcome();
                              onFinish();
                            },
                            child: const Text('Look around as a visitor'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
