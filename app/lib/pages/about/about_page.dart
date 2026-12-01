import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/pages/debug/debug_page.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/widget/local_send_logo.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final versionAsync = context.watch(versionProvider);
    final versionLabel = versionAsync.maybeWhen(
      data: (v) => 'v${v.version}',
      orElse: () => 'v3.0.0',
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(t.aboutPage.title),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YunSurface(
                  radius: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                  child: Column(
                    children: [
                      const LocalSendLogo(withText: true, showAuthor: true),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: YunColors.primarySoftOf(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          versionLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: YunColors.primaryOf(context),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '© 2026 Yunzy',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: YunColors.textMutedOf(context),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                YunSurface(
                  radius: 28,
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    t.aboutPage.description.join('\n\n'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                      color: YunColors.textOf(context),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                YunSurface(
                  radius: 28,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      _AboutInfoRow(
                        icon: Icons.person_outline_rounded,
                        label: t.aboutPage.author,
                        value: 'Yunzy',
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 68,
                        endIndent: 18,
                        color: YunColors.dividerOf(context),
                      ),
                      _AboutInfoRow(
                        icon: Icons.gavel_rounded,
                        label: 'Open-Source Licenses',
                        showChevron: true,
                        onTap: () {
                          showLicensePage(
                            context: context,
                            applicationName: 'YunConnect',
                            applicationVersion: versionLabel,
                            applicationLegalese: '© 2026 Yunzy',
                          );
                        },
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 68,
                        endIndent: 18,
                        color: YunColors.dividerOf(context),
                      ),
                      _AboutInfoRow(
                        icon: Icons.bug_report_outlined,
                        label: 'Debugging',
                        showChevron: true,
                        onTap: () async => context.push(() => const DebugPage()),
                      ),
                    ],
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

class _AboutInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final bool showChevron;
  final VoidCallback? onTap;

  const _AboutInfoRow({
    required this.icon,
    required this.label,
    this.value,
    this.showChevron = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: YunColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: YunColors.iconBlueOf(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: YunColors.textOf(context),
                  ),
                ),
              ),
              if (value != null)
                Text(
                  value!,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: YunColors.textMutedOf(context),
                  ),
                ),
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: YunColors.chevronOf(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
