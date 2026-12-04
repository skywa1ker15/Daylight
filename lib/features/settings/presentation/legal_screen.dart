import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../legal_content.dart';
import 'widgets/settings_widgets.dart';

/// Which legal document to show.
enum LegalDoc { privacy, terms }

/// Opens an external URL; overridable in tests.
final legalUrlLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Bundled privacy policy / terms, with an optional link to the web version.
class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  LegalDocument get _document => switch (doc) {
        LegalDoc.privacy => LegalContent.privacy,
        LegalDoc.terms => LegalContent.terms,
      };

  Future<void> _openWeb(BuildContext context, WidgetRef ref, String url) async {
    Haptics.light();
    var opened = false;
    try {
      opened = await ref.read(legalUrlLauncherProvider)(Uri.parse(url));
    } catch (e, st) {
      AppLogger.warning('Opening the web version failed.', e, st);
    }
    if (!opened && context.mounted) AppSnack.error(context, 'We couldn\'t open your browser.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final config = ref.watch(appConfigProvider);
    final document = _document;
    final webUrl = switch (doc) {
      LegalDoc.privacy => config.hasPrivacyUrl ? config.privacyUrl : null,
      LegalDoc.terms => config.hasTermsUrl ? config.termsUrl : null,
    };

    return DaylightPage(
      title: document.title,
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, settingsBottomPadding(context)),
        children: [
          GlassCard(
            tint: dl.accent,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TileIcon(icon: doc == LegalDoc.privacy ? Icons.privacy_tip_rounded : Icons.gavel_rounded),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(document.summary, style: AppText.body.copyWith(color: dl.textPrimary)),
                ),
              ],
            ),
          ),
          for (final section in document.sections) ...[
            const SizedBox(height: Space.lg),
            _SectionCard(section: section),
          ],
          if (webUrl != null) ...[
            const SizedBox(height: Space.xxl),
            DaylightButton.secondary(
              label: 'Open web version',
              icon: Icons.open_in_new_rounded,
              onPressed: () => _openWeb(context, ref, webUrl),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section});

  final LegalSection section;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(section.heading, style: AppText.headline.copyWith(color: dl.textPrimary)),
          ),
          for (final p in section.paragraphs) ...[
            const SizedBox(height: Space.sm),
            _LegalText(p),
          ],
          if (section.bullets.isNotEmpty) const SizedBox(height: Space.xs),
          for (final b in section.bullets) SettingsBullet(text: b),
        ],
      ),
    );
  }
}

/// Body text that highlights the publisher placeholder so it's obvious.
class _LegalText extends StatelessWidget {
  const _LegalText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final base = AppText.body.copyWith(color: dl.textSecondary);
    const marker = LegalContent.publisherPlaceholder;
    if (!text.contains(marker)) return SelectableText(text, style: base);
    final parts = text.split(marker);
    return SelectableText.rich(
      TextSpan(
        style: base,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            TextSpan(text: parts[i]),
            if (i < parts.length - 1)
              TextSpan(text: marker, style: base.copyWith(color: dl.warning, fontWeight: FontWeight.w600)),
          ],
        ],
      ),
    );
  }
}
