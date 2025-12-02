import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db.dart';

class DashboardStats {
  final int activeTables;
  final int runningSessions;
  final int pendingSessions;
  final double todayRevenue;

  DashboardStats({
    required this.activeTables,
    required this.runningSessions,
    required this.pendingSessions,
    required this.todayRevenue,
  });
}

final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) async {
  final db = await AppDb().db;

  int _intFrom(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return 0;
    final v = rows.first.values.first;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return 0;
  }

  double _doubleFrom(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return 0.0;
    final v = rows.first.values.first;
    if (v is num) return v.toDouble();
    return 0.0;
  }

  // Active tables
  final activeTablesRows = await db.rawQuery(
    "SELECT COUNT(*) AS c FROM tables WHERE status = 'active'",
  );
  final activeTables = _intFrom(activeTablesRows);

  // Running sessions (running + overdue)
  final runningRows = await db.rawQuery(
    "SELECT COUNT(*) AS c FROM sessions WHERE status IN ('running','overdue')",
  );
  final runningSessions = _intFrom(runningRows);

  // Pending sessions (ended but not marked paid)
  final pendingRows = await db.rawQuery(
    "SELECT COUNT(*) AS c FROM sessions WHERE status = 'ended'",
  );
  final pendingSessions = _intFrom(pendingRows);

  // Today revenue from payments
  final now = DateTime.now();
  final startOfDay = DateTime(now.year, now.month, now.day);
  final startMs = startOfDay.millisecondsSinceEpoch;
  final endMs = startOfDay.add(const Duration(days: 1)).millisecondsSinceEpoch;

  final revRows = await db.rawQuery(
    "SELECT SUM(amount_aed) AS s FROM payments WHERE paid_at >= ? AND paid_at < ? AND status = 'paid'",
    [startMs, endMs],
  );
  final todayRevenue = _doubleFrom(revRows);

  return DashboardStats(
    activeTables: activeTables,
    runningSessions: runningSessions,
    pendingSessions: pendingSessions,
    todayRevenue: todayRevenue,
  );
});

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();

    // Trigger a refresh once when the dashboard is first created
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshData();
    });
  }

  Future<void> _refreshData() async {
    // Invalidate the stats provider so it reloads from DB
    ref.invalidate(dashboardStatsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(dashboardStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: statsAsync.when(
          loading: () => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(
                height: 300,
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              ),
            ],
          ),
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: 300,
                child: Center(
                  child: Text('Failed to load dashboard: $e'),
                ),
              ),
            ],
          ),
          data: (stats) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overview',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                  ),
                  const SizedBox(height: 16),

                  // TOP ROW: Tables + Running
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          label: 'Active Tables',
                          value: stats.activeTables.toString(),
                          icon: Icons.table_bar,
                          color: Colors.indigo,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          label: 'Running Sessions',
                          value: stats.runningSessions.toString(),
                          icon: Icons.play_circle_fill,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // SECOND ROW: Pending + Today Revenue
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          label: 'Pending Payments',
                          value: stats.pendingSessions.toString(),
                          icon: Icons.pending_actions,
                          color: Colors.orange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          label: 'Today Revenue',
                          value: 'AED ${stats.todayRevenue.toStringAsFixed(2)}',
                          icon: Icons.attach_money,
                          color: Colors.teal,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  Text(
                    'Tips',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                  ),
                  const SizedBox(height: 8),
                  _hintTile(
                    context,
                    icon: Icons.tv,
                    title: 'Live Tables',
                    subtitle:
                        'Go to Live Tables screen to start/stop sessions.',
                  ),
                  _hintTile(
                    context,
                    icon: Icons.payments,
                    title: 'Sessions & Payments',
                    subtitle:
                        'Use Sessions screen to check status and settle pending payments.',
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: color.withOpacity(0.12),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.black54,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    color: Colors.black87,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hintTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.grey.shade200,
          child: Icon(icon, color: Colors.black87),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Colors.black87),
        ),
      ),
    );
  }
}
