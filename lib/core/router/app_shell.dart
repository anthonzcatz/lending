import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_dimensions.dart';
import '../widgets/realtime_sync.dart';
import '../theme/app_spacing.dart';

/// Adaptive primary navigation shell (§B3, adaptive layout):
/// - compact (<600): bottom NavigationBar
/// - medium (600–839): NavigationRail
/// - expanded (>=840): persistent sidebar
///
/// Branch state is preserved by StatefulShellRoute.indexedStack —
/// switching sections never resets a branch's stack or scroll.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _destinations = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.payments_outlined, Icons.payments, 'Loans'),
    (Icons.people_outline, Icons.people, 'Borrowers'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'Collections'),
    (Icons.more_horiz, Icons.more, 'More'),
  ];

  void _goBranch(int index) => shell.goBranch(
        index,
        initialLocation: index == shell.currentIndex,
      );

  @override
  Widget build(BuildContext context) {
    final layout = layoutClassFor(MediaQuery.sizeOf(context).width);
    return switch (layout) {
      LayoutClass.compact => _CompactShell(shell: shell, onSelect: _goBranch),
      LayoutClass.medium => _RailShell(shell: shell, onSelect: _goBranch),
      LayoutClass.expanded => _SidebarShell(shell: shell, onSelect: _goBranch),
    };
  }

  static List<NavigationDestination> navigationDestinations() => [
        for (final (icon, selectedIcon, label) in _destinations)
          NavigationDestination(
            icon: Icon(icon),
            selectedIcon: Icon(selectedIcon),
            label: label,
          ),
      ];
}

class _CompactShell extends StatelessWidget {
  const _CompactShell({required this.shell, required this.onSelect});

  final StatefulNavigationShell shell;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RealtimeSync(child: shell),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: onSelect,
        destinations: AppShell.navigationDestinations(),
      ),
    );
  }
}

class _RailShell extends StatelessWidget {
  const _RailShell({required this.shell, required this.onSelect});

  final StatefulNavigationShell shell;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: onSelect,
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (final (icon, selectedIcon, label) in AppShell._destinations)
                NavigationRailDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selectedIcon),
                  label: Text(label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: RealtimeSync(child: shell)),
        ],
      ),
    );
  }
}

class _SidebarShell extends StatelessWidget {
  const _SidebarShell({required this.shell, required this.onSelect});

  final StatefulNavigationShell shell;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: AppDimensions.sidebarWidth,
            color: scheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          Icons.account_balance,
                          color: scheme.onPrimary,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text('Lending', style: theme.textTheme.titleLarge),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (var i = 0; i < AppShell._destinations.length; i++)
                  _SidebarItem(
                    icon: AppShell._destinations[i].$1,
                    selectedIcon: AppShell._destinations[i].$2,
                    label: AppShell._destinations[i].$3,
                    selected: shell.currentIndex == i,
                    onTap: () => onSelect(i),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: RealtimeSync(child: shell)),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      selected ? selectedIcon : icon,
                      key: ValueKey(selected),
                      size: 20,
                      color:
                          selected ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
