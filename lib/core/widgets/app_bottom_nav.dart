import 'package:flutter/material.dart';

class AppNavItem {
  const AppNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.onTap,
    this.isSpecial = false,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final VoidCallback onTap;
  final bool isSpecial;
}

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.items,
  });

  final int currentIndex;
  final List<AppNavItem> items;

  @override
  Widget build(BuildContext context) => NavigationBar(
    selectedIndex: currentIndex,
    onDestinationSelected: (index) => items[index].onTap(),
    destinations: [
      for (final item in items)
        NavigationDestination(
          icon: Icon(
            item.icon,
            color: item.isSpecial
                ? Theme.of(context).colorScheme.secondary
                : null,
          ),
          selectedIcon: Icon(item.activeIcon),
          label: item.label,
        ),
    ],
  );
}
