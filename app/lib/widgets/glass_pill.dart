import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class GlassPill extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? tintColor;
  final Border? border;
  final VoidCallback? onTap;

  const GlassPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.borderRadius = 999,
    this.tintColor,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = tintColor ?? Colors.white.withValues(alpha: 0.92);

    Widget content = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(borderRadius),
            border:
                border ??
                Border.all(
                  color: AppColors.peatBrown.withValues(alpha: 0.14),
                  width: 1.2,
                ),
            boxShadow: [
              BoxShadow(
                color: AppColors.peatBrown.withValues(alpha: 0.10),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );

    if (onTap != null) {
      return GestureDetector(onTap: onTap, child: content);
    }
    return content;
  }
}

class FloatingNavPill extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;
  final int plannerCount;

  const FloatingNavPill({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    this.plannerCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPill(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      tintColor: const Color(0xFF1F1814).withValues(alpha: 0.95),
      border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _NavItem(
            icon: Icons.explore_rounded,
            label: 'Home',
            isSelected: currentIndex == 0,
            onTap: () => onChanged(0),
          ),
          const SizedBox(width: 2),
          _NavItem(
            icon: Icons.format_list_bulleted_rounded,
            label: 'Races',
            isSelected: currentIndex == 1,
            onTap: () => onChanged(1),
          ),
          const SizedBox(width: 2),
          _NavItem(
            icon: Icons.map_rounded,
            label: 'Map',
            isSelected: currentIndex == 2,
            onTap: () => onChanged(2),
          ),
          const SizedBox(width: 2),
          _NavItem(
            icon: Icons.calendar_month_rounded,
            label: plannerCount > 0 ? 'Plan ($plannerCount)' : 'Plan',
            isSelected: currentIndex == 3,
            onTap: () => onChanged(3),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.aubergine : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: isSelected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.72),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.72),
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
