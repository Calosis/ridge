import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/clubs/club_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'write_to.dart';

/// Where a link leads, by its address: students write "here" on their pages.
({String title, IconData icon}) linkLook(Uri link) {
  final host = link.host.toLowerCase();
  bool on(String site) => host == site || host.endsWith('.$site');
  return switch (true) {
    _ when on('instagram.com') => (
      title: 'Instagram',
      icon: PhosphorIconsDuotone.instagramLogo,
    ),
    _ when on('facebook.com') || on('fb.com') => (
      title: 'Facebook',
      icon: PhosphorIconsDuotone.facebookLogo,
    ),
    _ when on('whatsapp.com') || on('wa.me') => (
      title: 'WhatsApp',
      icon: PhosphorIconsDuotone.whatsappLogo,
    ),
    _ when on('tiktok.com') => (
      title: 'TikTok',
      icon: PhosphorIconsDuotone.tiktokLogo,
    ),
    _ when on('youtube.com') || on('youtu.be') => (
      title: 'YouTube',
      icon: PhosphorIconsDuotone.youtubeLogo,
    ),
    _ when on('discord.gg') || on('discord.com') => (
      title: 'Discord',
      icon: PhosphorIconsDuotone.discordLogo,
    ),
    _ => (title: 'Website', icon: PhosphorIconsDuotone.globe),
  };
}

/// Everything UCT publishes to reach a club by, and who looks after it.
class ClubContacts extends StatelessWidget {
  const ClubContacts({
    super.key,
    required this.club,
    required this.store,
    this.page,
    this.coordinator,
    this.mail,
  });

  final Club club;
  final CampusStore store;
  final ClubPage? page;
  final SportCoordinator? coordinator;

  /// The address that already has its button at the top of the page.
  final String? mail;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.atlantic;
    final mails = <ClubContact>[
      for (final contact in page?.contacts ?? const <ClubContact>[])
        if (contact.link.path.toLowerCase() != mail?.toLowerCase()) contact,
    ];
    final links = {?club.site, ...?page?.links};
    final person = coordinator;
    if (mails.isEmpty && links.isEmpty && person == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RidgeSection('Contact'),
        RidgeGroup(
          children: [
            for (final contact in mails)
              RidgeRow(
                icon: PhosphorIconsDuotone.envelopeSimple,
                color: paint,
                title: contact.label,
                subtitle: contact.label == contact.link.path
                    ? null
                    : contact.link.path,
                onTap: () => writeTo(context, store, contact.link.path),
              ),
            for (final link in links)
              RidgeRow(
                icon: linkLook(link).icon,
                color: paint,
                title: linkLook(link).title,
                subtitle: _where(link),
                external: linkLeaves(link),
                onTap: () =>
                    openLink(context, '$link', title: linkLook(link).title),
              ),
            if (person != null)
              RidgeRow(
                icon: PhosphorIconsDuotone.user,
                color: paint,
                title: person.name,
                subtitle: [
                  person.role,
                  if (person.office.isNotEmpty) person.office,
                ].join('\n'),
                subtitleLines: 3,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: RidgeSpace.xs,
                  children: [
                    if (person.phone case final phone?)
                      RidgeRoundButton(
                        icon: PhosphorIconsRegular.phone,
                        label: 'Call ${person.name}',
                        onTap: () => openLink(context, '$phone'),
                      ),
                    if (person.email case final email?)
                      RidgeRoundButton(
                        icon: PhosphorIconsRegular.envelopeSimple,
                        label: 'Write to ${person.name}',
                        onTap: () => writeTo(context, store, email.path),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// "@uct_archery" for a profile, the address for a website. Nothing for an
  /// invitation, whose address says nothing.
  static String? _where(Uri link) {
    final name = linkLook(link).title;
    if (name == 'Website') return link.host.replaceFirst('www.', '');
    if (name == 'WhatsApp' || name == 'Discord') return null;
    final parts = [
      for (final part in link.pathSegments)
        if (part.isNotEmpty) part,
    ];
    if (parts.isEmpty || parts.first == 'groups') return null;
    final profile = parts.first;
    return profile.startsWith('@') ? profile : '@$profile';
  }
}
