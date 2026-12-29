import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';

/// The signed-in app's frame: Home, Friends and Me in a bottom bar (prototype `m-home`). Each tab
/// keeps its own navigation stack. The Friends item carries the live incoming-request count.
///
/// In the new look the bar is dark on Home, whose page is a dark table (LAM-80).
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final dark = ref.watch(newLookEnabledProvider) && shell.currentIndex == 0;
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
      // Home has nothing to type in: the keyboard of a dialog above it covers the page instead of
      // squeezing it, which would paint its background again at every step.
      resizeToAvoidBottomInset: !dark,
      bottomNavigationBar: NavigationBarTheme(
        data: dark ? _darkBar(context) : NavigationBarTheme.of(context),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          backgroundColor: dark ? const Color(0xFF083528) : LammaColors.surface,
          indicatorColor: dark ? LammaColors.feltLight : const Color(0xFFE5F0EB),
          onDestinationSelected:
              (index) => shell.goBranch(index, initialLocation: index == shell.currentIndex),
          destinations: [
            NavigationDestination(
              key: const Key('nav-home'),
              icon: const Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: dark ? _darkAccent : LammaColors.felt),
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
      ),
    );
  }

  static const _darkAccent = Color(0xFFF0B94D);

  static NavigationBarThemeData _darkBar(BuildContext context) {
    Color colour(Set<WidgetState> states) =>
        states.contains(WidgetState.selected) ? _darkAccent : LammaColors.partner;
    final label = Theme.of(context).textTheme.labelMedium;
    return NavigationBarThemeData(
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => label?.copyWith(color: colour(states)),
      ),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(color: colour(states))),
    );
  }
}
