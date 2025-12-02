import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/db.dart';

class MenuCategoriesScreen extends StatefulWidget {
  const MenuCategoriesScreen({super.key});

  @override
  State<MenuCategoriesScreen> createState() => _MenuCategoriesScreenState();
}

class _MenuCategoriesScreenState extends State<MenuCategoriesScreen> {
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
        'menu_categories',
        orderBy: 'sort_order ASC, name COLLATE NOCASE',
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
        SnackBar(content: Text('Failed to load categories: $e')),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final name = (c['name'] as String?) ?? 'Category';
    final ok = await _confirm(
      context,
      'Delete Category',
      'Delete "$name"? All items under this category will become uncategorized (if you enforce that later manually).',
    );
    if (!ok) return;

    try {
      final db = await _db.db;
      await db.delete(
        'menu_categories',
        where: 'id = ?',
        whereArgs: [c['id']],
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Category deleted')),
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
                      Center(child: Text('No categories found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final c = _rows[i];
                      final name = (c['name'] as String?) ?? '';
                      final sortOrder = (c['sort_order'] as int?) ?? 0;

                      return ListTile(
                        title: Text(name),
                        subtitle: Text('Sort: $sortOrder'),
                        onTap: () {
                          // Jump to menu items filtered by this category (later we can add a filter)
                          context.push('/menu/items');
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Category',
                              icon: const Icon(Icons.edit, color: Colors.blueAccent),
                              onPressed: () async {
                                final changed = await context.push<bool>(
                                  '/menu/categories/edit/${c['id']}',
                                );
                                if (changed == true) {
                                  await _load();
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete Category',
                              icon: const Icon(Icons.delete, color: Colors.redAccent),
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
        title: const Text('Menu Categories'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add Category',
        onPressed: () async {
          final changed = await context.push<bool>('/menu/categories/new');
          if (changed == true) {
            await _load();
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
