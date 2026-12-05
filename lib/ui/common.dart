import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/campus_store.dart';
import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

const navy = RidgeColors.peakNavy;
const mint = Color(0xFFC6DECF);
const orange = Color(0xFFDA7B46);

Future<void> openLink(BuildContext context, String value) async {
  try {
    final uri = Uri.parse(value);
    if (!['https', 'tel', 'mailto', 'sms', 'geo'].contains(uri.scheme)) {
      throw const FormatException();
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw const FormatException();
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open this link. Please check that a browser or dialler is available.',
          ),
        ),
      );
    }
  }
}

String shortDate(DateTime value) =>
    '${value.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][value.month - 1]} ${value.year}';

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
    itemCount: children.length,
    itemBuilder: (context, index) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: RidgeEntrance(
          key: ValueKey((
            index,
            children[index].runtimeType,
            children[index].key,
          )),
          order: index,
          child: SizedBox(width: double.infinity, child: children[index]),
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.store, required this.id});

  final CampusStore store;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => IconButton(
      tooltip: store.isFavorite(id) ? 'Remove from saved' : 'Save',
      onPressed: () => store.toggleFavorite(id),
      icon: Icon(
        store.isFavorite(id)
            ? Icons.bookmark_rounded
            : Icons.bookmark_border_rounded,
      ),
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.info_outline_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: RidgeNote(text),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.search_off_rounded,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      RidgeEmpty(title: title, message: message);
}
