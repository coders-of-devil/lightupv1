import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/db.dart';

class UsersListScreen extends StatefulWidget {
  const UsersListScreen({super.key});
  @override
  State<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends State<UsersListScreen> {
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
      final rows = await db.query('users', orderBy: 'created_at DESC');
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load users: $e')),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> u) async {
    final display = (u['full_name'] as String?) ?? (u['email'] as String? ?? 'User');
    final ok = await _confirm(context, 'Delete User', 'Delete "$display"?');
    if (!ok) return;

    try {
      final db = await _db.db;
      await db.delete('users', where: 'id=?', whereArgs: [u['id']]); // may fail on FK
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed (in use?): $e')),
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
                      Center(child: Text('No users found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final u = _rows[i];
                      final name = (u['full_name'] as String?) ?? '';
                      final email = (u['email'] as String?) ?? '';
                      final role = (u['role'] as String?) ?? '';
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(name.isEmpty ? email : name,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('$email • $role'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit User',
                              icon: const Icon(Icons.edit, color: Colors.blueAccent),
                              onPressed: () async {
                                final changed = await context.push<bool>('/users/edit/${u['id']}');
                                if (changed == true) {
                                  await _load();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('User updated')),
                                    );
                                  }
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete User',
                              icon: const Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () => _delete(u),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Users'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add User',
        onPressed: () async {
          final changed = await context.push<bool>('/users/new');
          if (changed == true) {
            await _load();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('User added')),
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
