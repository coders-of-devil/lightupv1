import 'package:flutter/material.dart';

enum NavItem {
  dashboard(Icons.dashboard, 'Dashboard', '/dashboard'),
  tables(Icons.table_bar, 'Tables', '/tables'),
  sessions(Icons.timer, 'Sessions', '/sessions'),
  payments(Icons.receipt_long, 'Payments', '/payments'),
  users(Icons.group, 'Users', '/users'),         // Admin only
  settings(Icons.settings, 'Settings', '/settings');

  final IconData icon;
  final String label;
  final String route;
  const NavItem(this.icon, this.label, this.route);
}
