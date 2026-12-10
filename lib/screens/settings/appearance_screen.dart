import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// المظهر: اختيار خط التطبيق (Cairo / IBM Plex / Almarai / خط الآيفون) والوضع الفاتح أو الداكن
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('appearance'))),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 30),
        children: [
          SectionCard(
            title: context.tr('theme_mode'),
            icon: Icons.contrast_rounded,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode_rounded), label: Text(context.tr('light'))),
                ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_rounded), label: Text(context.tr('dark'))),
                ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto_rounded), label: Text(context.tr('auto'))),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) {
                HapticFeedback.selectionClick();
                s.setThemeMode(v.first);
              },
            ),
          ),
          SectionCard(
            title: context.tr('font'),
            icon: Icons.font_download_rounded,
            child: Column(
              children: [
                for (final f in AppFont.all)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Pressable(
                      onTap: () => s.setFont(f.id),
                      child: AnimatedContainer(
                        key: Key('font_${f.id}'),
                        duration: const Duration(milliseconds: 250),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: s.font == f.id ? Brand.orange.withValues(alpha: .12) : cs.surfaceContainerLow,
                          border: Border.all(color: s.font == f.id ? Brand.orange : cs.outlineVariant, width: s.font == f.id ? 1.6 : 1),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    f.label,
                                    style: TextStyle(fontFamily: f.family, fontWeight: FontWeight.w700, fontSize: 13, color: cs.outline),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    ar ? 'طلب جديد #482913 بقيمة 24.500 د.ك' : 'New order #482913 · 24.500 KWD',
                                    style: TextStyle(fontFamily: f.family, fontSize: 17, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    ar ? 'إدارة متجرك بسهولة من الآيفون' : 'Manage your store from your iPhone',
                                    style: TextStyle(fontFamily: f.family, fontSize: 14, color: cs.outline),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedScale(
                              scale: s.font == f.id ? 1 : 0,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutBack,
                              child: const Icon(Icons.check_circle_rounded, color: Brand.orange, size: 26),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
