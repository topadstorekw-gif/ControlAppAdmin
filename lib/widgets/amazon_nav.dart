import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class NavItem {
  const NavItem({required this.icon, required this.selectedIcon, required this.label, this.badge = 0});

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badge;
}

/// شريط تنقل سفلي بأسلوب تطبيق أمازون: خلفية بيضاء بخط علوي رفيع،
/// والتبويب المختار عليه شريط فيروزي فوق الأيقونة ينزلق بين التبويبات.
class AmazonNavBar extends StatelessWidget {
  const AmazonNavBar({super.key, required this.items, required this.index, required this.onTap});

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? Brand.navy2 : Colors.white;
    final active = dark ? const Color(0xFF5FD3E0) : Brand.teal;
    final idle = dark ? const Color(0xFFC9D1D9) : const Color(0xFF2F3337);
    return Material(
      color: bg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: dark ? const Color(0xFF37475A) : const Color(0xFFD5D9D9), width: .8)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .3 : .05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth / items.length;
                final rtl = Directionality.of(context) == TextDirection.rtl;
                final pos = rtl ? box.maxWidth - (index + 1) * w : index * w;
                return Stack(
                  children: [
                    // الشريط الفيروزي المنزلق أعلى التبويب المختار
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      top: 0,
                      left: pos + w * .2,
                      width: w * .6,
                      height: 3.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: active,
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: _Tab(
                              item: items[i],
                              selected: i == index,
                              active: active,
                              idle: idle,
                              onTap: () {
                                if (i != index) HapticFeedback.selectionClick();
                                onTap(i);
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.selected, required this.active, required this.idle, required this.onTap});

  final NavItem item;
  final bool selected;
  final Color active;
  final Color idle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? active : idle;
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.1 : 1,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              child: Badge(
                isLabelVisible: item.badge > 0,
                backgroundColor: Brand.sun,
                textColor: Brand.navy,
                label: Text(item.badge > 99 ? '99+' : '${item.badge}', style: const TextStyle(fontWeight: FontWeight.w800)),
                child: Icon(selected ? item.selectedIcon : item.icon, color: color, size: 26),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(fontFamily: DefaultTextStyle.of(context).style.fontFamily, fontSize: 11, height: 1.1, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, color: color),
              child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
