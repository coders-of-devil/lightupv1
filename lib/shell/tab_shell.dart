import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class TabShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const TabShell({
    super.key,
    required this.navigationShell,
  });

  // ----------------- TITLE LOGIC -----------------
  String _titleForBranch(BuildContext context, int branchIndex) {
    // Detect current route
    final location = GoRouterState.of(context).uri.toString();

    if (branchIndex == 0) {
      if (location.startsWith('/dashboard/live')) {
        return 'New Session';
      }
      return 'Dashboard';
    }

    switch (branchIndex) {
      case 1:
        return 'Tables';
      case 2:
        return 'Sessions';
      case 3:
        return 'Payments';
      case 4:
        return 'Users';
      case 5:
        return 'Settings';
      default:
        return 'LightUp';
    }
  }

  // ----------------- BOTTOM INDEX LOGIC -----------------
  int _bottomIndexForBranch(BuildContext context, int branchIndex) {
    final location = GoRouterState.of(context).uri.toString();

    // When on /dashboard/live → highlight New Order
    if (branchIndex == 0) {
      if (location.startsWith('/dashboard/live')) {
        return 1; // New Order
      }
      return 0; // Dashboard
    }

    // Sessions / Payments use their own index
    if (branchIndex >= 0 && branchIndex <= 3) {
      return branchIndex;
    }

    // Users & Settings show Dashboard tab as selected
    return 0;
  }

  // ----------------- BRANCH MAPPING -----------------
  int _branchForBottomIndex(int bottomIndex) {
    switch (bottomIndex) {
      case 0:
        return 0; // Dashboard
      case 1:
        return 0; // New Order uses Dashboard branch
      case 2:
        return 2; // Sessions
      case 3:
        return 3; // Payments
      default:
        return 0;
    }
  }

  // ----------------- HANDLE BOTTOM NAVIGATION -----------------
  void _onBottomTap(BuildContext context, int bottomIndex) {
    final currentBranch = navigationShell.currentIndex;

    // 🔹 DASHBOARD tab -> force /dashboard
    if (bottomIndex == 0) {
      navigationShell.goBranch(0, initialLocation: false);
      context.go('/dashboard');
      return;
    }

    // 🔹 NEW ORDER tab -> force /dashboard/live
    if (bottomIndex == 1) {
      navigationShell.goBranch(0, initialLocation: false);
      context.go('/dashboard/live');
      return;
    }

    // 🔹 Other tabs behave as before
    final targetBranch = _branchForBottomIndex(bottomIndex);

    navigationShell.goBranch(
      targetBranch,
      initialLocation: targetBranch == currentBranch,
    );
  }

  // ----------------- BUILD UI -----------------
  @override
  Widget build(BuildContext context) {
    final currentBranch = navigationShell.currentIndex;
    final bottomIndex = _bottomIndexForBranch(context, currentBranch);

    return Scaffold(
      appBar: AppBar(
        title: Text(_titleForBranch(context, currentBranch)),
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
      ),

      // Drawer
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const DrawerHeader(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    'LightUp Menu',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

              // DASHBOARD (now explicitly /dashboard)
              ListTile(
                leading: const Icon(Icons.dashboard),
                title: const Text('Dashboard'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(0, initialLocation: false);
                  context.go('/dashboard');
                },
              ),

              // NEW SESSION / LIVE TABLES (same page as New Order)
              ListTile(
                leading: const Icon(Icons.play_circle_fill),
                title: const Text('New Session (Live)'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(0, initialLocation: false);
                  context.go('/dashboard/live');
                },
              ),

              const Divider(),

              // TABLES (CRUD)
              ListTile(
                leading: const Icon(Icons.table_bar),
                title: const Text('Tables'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(1, initialLocation: true);
                },
              ),

              // MENU CATEGORIES
              ListTile(
                leading: const Icon(Icons.category),
                title: const Text('Menu Categories'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(1, initialLocation: false);
                  context.go('/menu/categories');
                },
              ),

              // MENU ITEMS
              ListTile(
                leading: const Icon(Icons.restaurant_menu),
                title: const Text('Menu Items'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(1, initialLocation: false);
                  context.go('/menu/items');
                },
              ),

              // USERS
              ListTile(
                leading: const Icon(Icons.group),
                title: const Text('Users'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(4, initialLocation: true);
                },
              ),

              ListTile(
                leading: const Icon(Icons.person),
                title: const Text('Customers'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(4, initialLocation: false);
                  context.go('/customers');
                },
              ),

              // SETTINGS
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text('Settings'),
                onTap: () {
                  Navigator.of(context).pop();
                  navigationShell.goBranch(5, initialLocation: true);
                },
              ),
            ],
          ),
        ),
      ),

      body: navigationShell,

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: bottomIndex,
        onTap: (i) => _onBottomTap(context, i),
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.play_circle_fill),
            label: 'New Order',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.timer),
            label: 'Order Que',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.receipt_long),
            label: 'Payments',
          ),
        ],
      ),
    );
  }
}
