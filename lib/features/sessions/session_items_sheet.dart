import 'package:flutter/material.dart';

import '../../core/db.dart';
import '../../core/time.dart';

class SessionItemsEditorSheet extends StatefulWidget {
  final String sessionId;

  const SessionItemsEditorSheet({
    super.key,
    required this.sessionId,
  });

  @override
  State<SessionItemsEditorSheet> createState() =>
      _SessionItemsEditorSheetState();
}

class _SessionItemsEditorSheetState extends State<SessionItemsEditorSheet> {
  final _db = AppDb();
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  double _asDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  int _asInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  Future<void> _loadItems() async {
    setState(() => _loading = true);
    try {
      final db = await _db.db;
      final rows = await db.rawQuery('''
        SELECT si.id,
               si.menu_item_id,
               si.qty,
               si.unit_price_aed,
               COALESCE(si.line_total_aed, (si.qty * si.unit_price_aed)) AS line_total_aed,
               mi.name       AS item_name,
               mi.type       AS item_type,
               mi.sku        AS item_sku
        FROM session_items si
        JOIN menu_items mi ON mi.id = si.menu_item_id
        WHERE si.session_id = ?
        ORDER BY si.created_at ASC
      ''', [widget.sessionId]);

      if (!mounted) return;
      setState(() {
        _items = rows;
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

  double _itemsTotal() {
    double sum = 0;
    for (final row in _items) {
      final t = _asDouble(row['line_total_aed']);
      sum += t;
    }
    return sum;
  }

  Future<void> _deleteItem(Map<String, dynamic> row) async {
    final ok = await _confirm(
      context,
      'Remove item',
      'Remove "${row['item_name'] ?? 'Item'}" from this session?',
    );
    if (!ok) return;

    try {
      final db = await _db.db;
      await db.delete(
        'session_items',
        where: 'id = ?',
        whereArgs: [row['id']],
      );
      await _loadItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to delete: $e')),
      );
    }
  }

  Future<void> _addItem() async {
    final db = await _db.db;

    // Load active menu items
    final menuItems = await db.query(
      'menu_items',
      where: 'is_active = 1',
      orderBy: 'name COLLATE NOCASE',
    );

    if (!mounted) return;

    if (menuItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active menu items found. Create items first.'),
        ),
      );
      return;
    }

    final result = await showDialog<_ItemInputResult>(
      context: context,
      builder: (dialogCtx) {
        String? selectedId = menuItems.first['id'] as String?;
        double price =
            (menuItems.first['price_aed'] as num?)?.toDouble() ?? 0.0;
        final qtyController = TextEditingController(text: '1');
        final priceController =
            TextEditingController(text: price.toStringAsFixed(2));

        return AlertDialog(
          title: const Text('Add Item'),
          content: StatefulBuilder(
            builder: (ctx, setState) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: selectedId,
                      decoration: const InputDecoration(
                        labelText: 'Item',
                      ),
                      items: [
                        for (final m in menuItems)
                          DropdownMenuItem(
                            value: m['id'] as String,
                            child: Text(
                              (m['name'] as String?) ?? '',
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() {
                          selectedId = v;
                          final found = menuItems.firstWhere(
                            (e) => e['id'] == v,
                            orElse: () => {},
                          );
                          if (found.isNotEmpty) {
                            final p = (found['price_aed'] as num?)
                                    ?.toDouble() ??
                                0.0;
                            priceController.text = p.toStringAsFixed(2);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: qtyController,
                      keyboardType:
                          const TextInputType.numberWithOptions(
                        decimal: false,
                        signed: false,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Quantity',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: priceController,
                      keyboardType:
                          const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: false,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Unit Price (AED)',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final q =
                    int.tryParse(qtyController.text.trim());
                final p = double.tryParse(
                    priceController.text.trim());
                if (selectedId == null ||
                    q == null ||
                    q <= 0 ||
                    p == null) {
                  ScaffoldMessenger.of(dialogCtx).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Enter valid quantity and price'),
                    ),
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(
                  _ItemInputResult(
                    menuItemId: selectedId!,
                    qty: q,
                    unitPrice: p,
                  ),
                );
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    if (!mounted || result == null) return;

    // Insert into session_items
    try {
      final now = nowMs();
      final lineTotal = result.qty * result.unitPrice;
      await db.insert('session_items', {
        'id': const UuidStub().newId(),
        'session_id': widget.sessionId,
        'menu_item_id': result.menuItemId,
        'qty': result.qty,
        'unit_price_aed': result.unitPrice,
        'line_total_aed': lineTotal,
        'created_at': now,
        'updated_at': now,
      });
      await _loadItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to add item: $e')),
      );
    }
  }

  String _buildItemSubtitle(Map<String, dynamic> row) {
    final qty = _asInt(row['qty']);
    final unitPrice = _asDouble(row['unit_price_aed']);
    final total = _asDouble(row['line_total_aed']);
    final sku = (row['item_sku'] as String?) ?? '';
    final type = (row['item_type'] as String?) ?? '';

    final parts = <String>[];
    parts.add('$qty × AED ${unitPrice.toStringAsFixed(2)}');
    parts.add('= AED ${total.toStringAsFixed(2)}');
    if (sku.isNotEmpty) parts.add('SKU: $sku');
    if (type.isNotEmpty) parts.add(type);

    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: bottomInset + 16,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // drag handle
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              children: [
                Text(
                  'Session Items',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addItem,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? Center(
                          child: Text(
                            'No items added yet.',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Colors.grey.shade700,
                                ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final row = _items[i];
                            return Card(
                              margin:
                                  const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                title: Text(
                                  (row['item_name'] as String?) ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  _buildItemSubtitle(row),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(
                                    Icons.delete,
                                    color: Colors.redAccent,
                                  ),
                                  onPressed: () => _deleteItem(row),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Items total: AED ${_itemsTotal().toStringAsFixed(2)}',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple struct-like holder for dialog result
class _ItemInputResult {
  final String menuItemId;
  final int qty;
  final double unitPrice;

  _ItemInputResult({
    required this.menuItemId,
    required this.qty,
    required this.unitPrice,
  });
}

/// Tiny inline ID helper (if you don't want to import `uuid` here)
class UuidStub {
  const UuidStub();
  String newId() {
    final ms = nowMs();
    final rand = (ms ^ (ms >> 11)).abs();
    return 'si-$ms-$rand';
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
