import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/db.dart';

class MenuItemsScreen extends StatefulWidget {
  const MenuItemsScreen({super.key});

  @override
  State<MenuItemsScreen> createState() => _MenuItemsScreenState();
}

class _MenuItemsScreenState extends State<MenuItemsScreen> {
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
      // Join with categories (left join)
      final rows = await db.rawQuery('''
        SELECT i.*, c.name AS category_name
        FROM menu_items i
        LEFT JOIN menu_categories c ON c.id = i.category_id
        ORDER BY c.sort_order ASC, c.name COLLATE NOCASE, i.name COLLATE NOCASE
      ''');
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load items: $e')),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final name = (item['name'] as String?) ?? 'Item';
    final ok = await _confirm(
      context,
      'Delete Item',
      'Delete "$name"? This will also affect session items using it.',
    );
    if (!ok) return;

    try {
      final db = await _db.db;
      await db.delete(
        'menu_items',
        where: 'id = ?',
        whereArgs: [item['id']],
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  String _typeLabel(String? type) {
    switch (type) {
      case 'game':
        return 'Game';
      case 'food':
        return 'Food';
      case 'drink':
        return 'Drink';
      default:
        return 'Other';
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
                      Center(child: Text('No items found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _rows[i];
                      final name = (item['name'] as String?) ?? '';
                      final price = (item['price_aed'] as num?)?.toDouble() ?? 0.0;
                      final sku = (item['sku'] as String?) ?? '';
                      final catName =
                          (item['category_name'] as String?) ?? 'Uncategorized';
                      final type = _typeLabel(item['type'] as String?);
                      final active = (item['is_active'] as int? ?? 1) == 1;

                      final subtitle = [
                        'Category: $catName',
                        if (sku.isNotEmpty) 'SKU: $sku',
                        type,
                        'AED ${price.toStringAsFixed(2)}',
                        active ? 'Active' : 'Inactive',
                      ].join(' · ');

                      return ListTile(
                        title: Text(name),
                        subtitle: Text(subtitle),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Item',
                              icon: const Icon(Icons.edit, color: Colors.blueAccent),
                              onPressed: () async {
                                final changed = await context.push<bool>(
                                  '/menu/items/edit/${item['id']}',
                                );
                                if (changed == true) {
                                  await _load();
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete Item',
                              icon: const Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () => _delete(item),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu Items'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add Item',
        onPressed: () async {
          final changed = await context.push<bool>('/menu/items/new');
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
