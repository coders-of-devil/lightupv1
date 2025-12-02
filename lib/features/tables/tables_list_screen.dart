import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/db.dart';
import '../../data/repositories/tables_repo.dart';
import '../dashboard/dashboard_providers.dart';

class TablesListScreen extends StatefulWidget {
  const TablesListScreen({super.key});
  @override
  State<TablesListScreen> createState() => _TablesListScreenState();
}

class _TablesListScreenState extends State<TablesListScreen> {
  final _repo = TablesRepo();
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _repo.listActive();
      if (!mounted) return;
      setState(() {
        _rows = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load tables: $e')),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    // Safely compute a display name without nested quotes
    final displayName =
        (row['name'] as String?) ?? 'Table ${row['table_number']}';

    final ok = await _confirm(
      context,
      'Delete Table',
      'Are you sure you want to delete "$displayName"?',
    );
    if (!ok) return;

    try {
      final db = await AppDb().db;
      await db.delete('tables', where: 'id=?', whereArgs: [row['id']]);
      bumpTablesTick(context);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Table deleted successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _load,
            child: _rows.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 160),
                      Center(child: Text('No tables found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = _rows[i];
                      final tableNumber = r['table_number'];
                      final relay = r['relay_channel'];
                      final rate = r['base_rate_aed'];
                      final name = (r['name'] as String?) ?? 'Table $tableNumber';

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blueGrey.shade100,
                          child: Text(
                            '$tableNumber',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('Relay $relay • AED $rate / hr'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Table',
                              icon: const Icon(Icons.edit,
                                  color: Colors.blueAccent),
                              onPressed: () async {
                                final changed = await context.push<bool>(
                                  '/tables/edit/${r['id']}',
                                );
                                if (changed == true) {
                                  await _load();
                                  bumpTablesTick(context);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content:
                                            Text('Table updated successfully'),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete Table',
                              icon: const Icon(Icons.delete,
                                  color: Colors.redAccent),
                              onPressed: () => _delete(r),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Billiard Tables'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add Table',
        onPressed: () async {
          final changed = await context.push<bool>('/tables/new');
          if (changed == true) {
            await _load();
            bumpTablesTick(context);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Table added successfully')),
              );
            }
          }
        },
        child: const Icon(Icons.add),
      ),
      body: body,
    );
  }
}

/// Small confirm dialog helper.
/// Returns true if the user pressed "Yes".
Future<bool> _confirm(BuildContext context, String title, String message) async {
  final res = await showDialog<bool>(
    context: context,
    useRootNavigator: false,      // <— attach to current branch navigator
    barrierDismissible: false,    // <— no tap-outside to dismiss
    builder: (dialogCtx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false), // <— pop dialog only
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),  // <— pop dialog only
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  return res ?? false;
}
