import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'nav_items.dart';

class AppShell extends StatelessWidget {
  final Widget child;
  final NavItem active;
  final bool showUsers;
  const AppShell({super.key, required this.child, required this.active, this.showUsers = true});

  @override
  Widget build(BuildContext context) {
    final items = [
      NavItem.dashboard, NavItem.tables, NavItem.sessions, NavItem.payments,
      if (showUsers) NavItem.users, NavItem.settings
    ];

    return LayoutBuilder(builder: (ctx, c) {
      final isWide = c.maxWidth >= 900;
      if (isWide) {
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: items.indexOf(active),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final i in items) NavigationRailDestination(
                    icon: Icon(i.icon), label: Text(i.label)),
                ],
                onDestinationSelected: (idx) => context.go(items[idx].route),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: child),
            ],
          ),
        );
      }
      // Phone: bottom nav
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: items.indexOf(active),
          destinations: [for (final i in items) NavigationDestination(icon: Icon(i.icon), label: i.label)],
          onDestinationSelected: (idx) => context.go(items[idx].route),
        ),
      );
    });
  }
}
