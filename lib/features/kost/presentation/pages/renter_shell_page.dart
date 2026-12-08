import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_bottom_nav.dart';

class RenterShellPage extends StatelessWidget {
  final Widget child;
  const RenterShellPage({super.key, required this.child});

  int _getCurrentIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    if (loc.startsWith(AppRoutes.papibot)) return 1;
    if (loc.startsWith(AppRoutes.myRooms)) return 2;
    if (loc.startsWith(AppRoutes.renterProfile)) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _getCurrentIndex(context);
    return Scaffold(
      body: child,
      bottomNavigationBar: AppBottomNav(
        currentIndex: currentIndex,
        items: [
          AppNavItem(
            icon: Icons.search_outlined,
            activeIcon: Icons.search_rounded,
            label: 'Cari Kost',
            onTap: () => context.go(AppRoutes.renterHome),
          ),
          AppNavItem(
            icon: Icons.smart_toy_outlined,
            activeIcon: Icons.smart_toy_rounded,
            label: 'PapiBot',
            onTap: () => context.go(AppRoutes.papibot),
            isSpecial: true,
          ),
          AppNavItem(
            icon: Icons.bed_outlined,
            activeIcon: Icons.bed_rounded,
            label: 'Kamar Saya',
            onTap: () => context.go(AppRoutes.myRooms),
          ),
          AppNavItem(
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: 'Profil',
            onTap: () => context.go(AppRoutes.renterProfile),
          ),
        ],
      ),
    );
  }
}
