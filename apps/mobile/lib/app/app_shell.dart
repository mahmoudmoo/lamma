import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';

/// The signed-in app's frame: Home, Friends and Me in a bottom bar (prototype `m-home`). Each tab
/// keeps its own navigation stack. The Friends item carries the live incoming-request count.
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final requests = ref.watch(incomingRequestCountProvider);
    Widget friendsIcon(IconData icon) =>
        requests == 0
            ? Icon(icon)
            : Badge(
              key: const Key('friends-nav-badge'),
              backgroundColor: LammaColors.redSuit,
              label: CountBadgeLabel(count: requests),
              child: Icon(icon),
            );
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        backgroundColor: LammaColors.surface,
        indicatorColor: const Color(0xFFE5F0EB),
        onDestinationSelected:
            (index) => shell.goBranch(index, initialLocation: index == shell.currentIndex),
        destinations: [
          NavigationDestination(
            key: const Key('nav-home'),
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home, color: LammaColors.felt),
            label: l10n.navHome,
          ),
          NavigationDestination(
            key: const Key('nav-friends'),
            icon: friendsIcon(Icons.group_outlined),
            selectedIcon: friendsIcon(Icons.group),
            label: l10n.navFriends,
          ),
          NavigationDestination(
            key: const Key('nav-profile'),
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person, color: LammaColors.felt),
            label: l10n.navProfile,
          ),
        ],
      ),
    );
  }
}
