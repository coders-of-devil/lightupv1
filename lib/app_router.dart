import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Splash & Auth
import 'features/splash/splash_screen.dart';
import 'features/auth/login_screen.dart';

// Tabs
import 'features/dashboard/dashboard_screen.dart';
import 'features/tables/live_tables_screen.dart';   // 👈 LIVE SESSION GRID
import 'features/tables/tables_list_screen.dart';
import 'features/tables/table_form_screen.dart';
import 'features/sessions/sessions_list_screen.dart';
import 'features/payments/payments_list_screen.dart';
import 'features/users/users_list_screen.dart';
import 'features/users/user_form_screen.dart';
import 'features/settings/settings_screen.dart';
// NEW: Menu
import 'features/menu/menu_categories_screen.dart';
import 'features/menu/menu_category_form_screen.dart';
import 'features/menu/menu_items_screen.dart';
import 'features/menu/menu_item_form_screen.dart';


// NEW: Customers
import 'features/customers/customers_list_screen.dart';
import 'features/customers/customer_form_screen.dart';

// Shell
import 'shell/tab_shell.dart';

final _rootKey  = GlobalKey<NavigatorState>();
final _dashKey  = GlobalKey<NavigatorState>();
final _tblKey   = GlobalKey<NavigatorState>();
final _sessKey  = GlobalKey<NavigatorState>();
final _payKey   = GlobalKey<NavigatorState>();
final _userKey  = GlobalKey<NavigatorState>();
final _setKey   = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (_, __) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (_, __) => const LoginScreen(),
    ),

    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          TabShell(navigationShell: navigationShell),
      branches: [
        // ---------------------------
        // 0 — DASHBOARD TAB
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _dashKey,
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (_, __) => const DashboardScreen(),
              routes: [
                // Live session grid
                GoRoute(
                  path: 'live',                  // /dashboard/live
                  builder: (_, __) =>
                      const LiveTablesScreen(),
                ),
              ],
            ),
          ],
        ),

        // ---------------------------
        // 1 — TABLES TAB (CRUD)
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _tblKey,
          routes: [
            GoRoute(
              path: '/tables',
              builder: (_, __) => const TablesListScreen(),
              routes: [
                GoRoute(
                  path: 'new',          // /tables/new
                  builder: (_, __) => const TableFormScreen(),
                ),
                GoRoute(
                  path: 'edit/:id',     // /tables/edit/123
                  builder: (c, s) =>
                      TableFormScreen(id: s.pathParameters['id']),
                ),
              ],
            ),

            // NEW: Menu categories
            GoRoute(
              path: '/menu/categories',
              builder: (_, __) => const MenuCategoriesScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (_, __) => const MenuCategoryFormScreen(),
                ),
                GoRoute(
                  path: 'edit/:id',
                  builder: (c, s) =>
                      MenuCategoryFormScreen(id: s.pathParameters['id']),
                ),
              ],
            ),

            // NEW: Menu items
            GoRoute(
              path: '/menu/items',
              builder: (_, __) => const MenuItemsScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (_, __) => const MenuItemFormScreen(),
                ),
                GoRoute(
                  path: 'edit/:id',
                  builder: (c, s) =>
                      MenuItemFormScreen(id: s.pathParameters['id']),
                ),
              ],
            ),
          ],
        ),

        // ---------------------------
        // 2 — SESSIONS TAB
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _sessKey,
          routes: [
            GoRoute(
              path: '/sessions',
              builder: (_, __) => const SessionsListScreen(),
            ),
          ],
        ),

        // ---------------------------
        // 3 — PAYMENTS TAB
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _payKey,
          routes: [
            GoRoute(
              path: '/payments',
              builder: (_, __) => const PaymentsListScreen(),
            ),
          ],
        ),

        // ---------------------------
        // 4 — USERS & CUSTOMERS TAB
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _userKey,
          routes: [
            GoRoute(
              path: '/users',
              builder: (_, __) => const UsersListScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (_, __) => const UserFormScreen(),
                ),
                GoRoute(
                  path: 'edit/:id',
                  builder: (c, s) =>
                      UserFormScreen(id: s.pathParameters['id']),
                ),
              ],
            ),

            // NEW: Customers under same branch
            GoRoute(
              path: '/customers',
              builder: (_, __) => const CustomersListScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (_, __) => const CustomerFormScreen(),
                ),
                GoRoute(
                  path: 'edit/:id',
                  builder: (c, s) =>
                      CustomerFormScreen(id: s.pathParameters['id']),
                ),
              ],
            ),
          ],
        ),

        // ---------------------------
        // 5 — SETTINGS TAB
        // ---------------------------
        StatefulShellBranch(
          navigatorKey: _setKey,
          routes: [
            GoRoute(
              path: '/settings',
              builder: (_, __) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
