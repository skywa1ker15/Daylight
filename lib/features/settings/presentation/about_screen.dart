import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/settings_providers.dart';
import '../legal_content.dart';
import 'widgets/settings_widgets.dart';

/// Registers the bundled Inter font's OFL licence with Flutter's licence
/// registry (once), so it appears on the open-source licences page.
void ensureFontLicensesRegistered() {
  if (_fontLicenseRegistered) return;
  _fontLicenseRegistered = true;
  LicenseRegistry.addLicense(() => Stream.value(
        const LicenseEntryWithLineBreaks(['Inter (font)'], LegalContent.interLicense),
      ));
}

bool _fontLicenseRegistered = false;

/// Brand, version, credits and open-source licences.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  void _showLicenses(BuildContext context, String? version) {
    ensureFontLicensesRegistered();
    Haptics.light();
    showLicensePage(
      context: context,
      applicationName: 'Daylight',
      applicationVersion: version,
      applicationIcon: const Padding(
        padding: EdgeInsets.all(Space.md),
        child: BrandMark(size: 64),
      ),
    );
  }

  void _showFontLicense(BuildContext context) {
    showGlassSheet<void>(
      context,
      title: 'Inter typeface',
      builder: (context) => SingleChildScrollView(
        child: SelectableText(
          LegalContent.interLicense,
          style: AppText.caption.copyWith(color: context.dl.textSecondary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final version = ref.watch(appVersionProvider);
    final versionLabel = version.when(
      data: (v) => v.label,
      loading: () => '…',
      error: (_, _) => 'Unavailable',
    );

    return DaylightPage(
      title: 'About',
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, settingsBottomPadding(context)),
        children: [
          GlassCard(
            blur: true,
            padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.xxl),
            child: Column(
              children: [
                const BrandMark(size: 84),
                const SizedBox(height: Space.lg),
                Text('Daylight', style: AppText.display.copyWith(color: dl.textPrimary)),
                const SizedBox(height: Space.xs),
                Text('Version $versionLabel', style: AppText.caption.copyWith(color: dl.textTertiary)),
                const SizedBox(height: Space.lg),
                Text(
                  'A calm home for your habits, routines and the small things that make a good day.',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
          DaylightListGroup(
            header: 'Credits',
            children: [
              DaylightListTile(
                icon: Icons.text_fields_rounded,
                title: 'Inter typeface',
                subtitle: 'By Rasmus Andersson · SIL Open Font License 1.1',
                onTap: () => _showFontLicense(context),
              ),
              DaylightListTile(
                icon: Icons.code_rounded,
                title: 'Open-source licences',
                subtitle: 'Built with Flutter and open-source packages',
                onTap: () => _showLicenses(context, version.value?.label),
              ),
            ],
          ),
          DaylightListGroup(
            header: 'Legal',
            children: [
              DaylightListTile(
                icon: Icons.privacy_tip_rounded,
                title: 'Privacy policy',
                onTap: () => context.push(Routes.privacy),
              ),
              DaylightListTile(
                icon: Icons.gavel_rounded,
                title: 'Terms of use',
                onTap: () => context.push(Routes.terms),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Daylight sun mark in a glass circle.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: 'Daylight',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
          border: GlassStyle.border(dl),
          boxShadow: [BoxShadow(color: dl.accent.withValues(alpha: 0.22), blurRadius: size / 2)],
        ),
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => dl.accentGradient.createShader(bounds),
          child: Icon(Icons.wb_sunny_rounded, size: size * 0.46, color: const Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}
