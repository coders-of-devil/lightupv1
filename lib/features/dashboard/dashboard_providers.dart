import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db.dart';

/// 🔔 Tick provider: bump this to force tables reload in the dashboard
final tablesTickProvider = StateProvider<int>((_) => 0);

/// Query active tables. Re-runs whenever [tablesTickProvider] changes.
final tablesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(tablesTickProvider); // triggers reload on tick
  final db = await AppDb().db;
  // join with sessions to see if any active
  final result = await db.rawQuery('''
    SELECT t.*, 
      CASE WHEN EXISTS (
        SELECT 1 FROM sessions s 
        WHERE s.table_id = t.id AND s.status = 'running'
      ) THEN 1 ELSE 0 END AS active_session
    FROM tables t
    WHERE t.status = 'active'
    ORDER BY t.table_number ASC
  ''');
  return result;
});

/// Optional: convenience helper to bump the tick from any widget.
/// Usage: bumpTablesTick(context);
void bumpTablesTick(BuildContext context) {
  ProviderScope.containerOf(context, listen: false)
      .read(tablesTickProvider.notifier)
      .state++;
}
