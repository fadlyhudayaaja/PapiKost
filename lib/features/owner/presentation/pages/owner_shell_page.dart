import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_bottom_nav.dart';

class OwnerShellPage extends StatelessWidget {
  final Widget child;
  const OwnerShellPage({super.key, required this.child});

  int _getCurrentIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    if (loc.startsWith(AppRoutes.reservationManagement)) return 1;
    if (loc.startsWith(AppRoutes.ownerTickets)) return 2;
    if (loc.startsWith(AppRoutes.ownerProfile)) return 3;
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
            icon: Icons.dashboard_outlined,
            activeIcon: Icons.dashboard_rounded,
            label: 'Dashboard',
            onTap: () => context.go(AppRoutes.ownerDashboard),
          ),
          AppNavItem(
            icon: Icons.list_alt_outlined,
            activeIcon: Icons.list_alt_rounded,
            label: 'Reservasi',
            onTap: () => context.go(AppRoutes.reservationManagement),
          ),
          AppNavItem(
            icon: Icons.build_outlined,
            activeIcon: Icons.build_rounded,
            label: 'Tiket',
            onTap: () => context.go(AppRoutes.ownerTickets),
          ),
          AppNavItem(
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: 'Profil',
            onTap: () => context.go(AppRoutes.ownerProfile),
          ),
        ],
      ),
    );
  }
}
