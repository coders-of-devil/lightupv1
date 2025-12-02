import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/db.dart';

class CustomersListScreen extends StatefulWidget {
  const CustomersListScreen({super.key});

  @override
  State<CustomersListScreen> createState() => _CustomersListScreenState();
}

class _CustomersListScreenState extends State<CustomersListScreen> {
  final _db = AppDb();
  bool _loading = true;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final db = await _db.db;
      final rows = await db.query(
        'customers',
        orderBy: 'name COLLATE NOCASE',
      );
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load customers: $e')),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final display = (c['name'] as String?) ?? 'Customer';
    final ok = await _confirm(context, 'Delete Customer', 'Delete "$display"?');
    if (!ok) return;

    try {
      final db = await _db.db;
      await db.delete(
        'customers',
        where: 'id = ?',
        whereArgs: [c['id']],
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer deleted')),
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
                      Center(child: Text('No customers found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final c = _rows[i];
                      final name = (c['name'] as String?) ?? '';
                      final phone = (c['phone'] as String?) ?? '';
                      final email = (c['email'] as String?) ?? '';

                      final subtitleParts = [
                        if (phone.isNotEmpty) phone,
                        if (email.isNotEmpty) email,
                      ];
                      final subtitle = subtitleParts.join(' · ');

                      return ListTile(
                        title: Text(name),
                        subtitle: subtitle.isEmpty ? null : Text(subtitle),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Customer',
                              icon: const Icon(Icons.edit, color: Colors.blueAccent),
                              onPressed: () async {
                                final changed = await context
                                    .push<bool>('/customers/edit/${c['id']}');
                                if (changed == true) {
                                  await _load();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('Customer updated')),
                                    );
                                  }
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete Customer',
                              icon:
                                  const Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () => _delete(c),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add Customer',
        onPressed: () async {
          final changed = await context.push<bool>('/customers/new');
          if (changed == true) {
            await _load();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Customer added')),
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

Future<bool> _confirm(
  BuildContext context,
  String title,
  String message,
) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  return res ?? false;
}
