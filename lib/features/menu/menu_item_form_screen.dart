import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/db.dart';
import '../../core/time.dart';

class MenuItemFormScreen extends StatefulWidget {
  final String? id;
  const MenuItemFormScreen({super.key, this.id});

  @override
  State<MenuItemFormScreen> createState() => _MenuItemFormScreenState();
}

class _MenuItemFormScreenState extends State<MenuItemFormScreen> {
  final _db = AppDb();
  final _uuid = const Uuid();

  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _price = TextEditingController();
  String? _type = 'game';
  String? _categoryId;
  bool _isActive = true;

  bool _initializing = true;
  bool _saving = false;

  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final db = await _db.db;
      final cats = await db.query(
        'menu_categories',
        orderBy: 'sort_order ASC, name COLLATE NOCASE',
      );
      _categories = cats;

      if (widget.id != null) {
        final rows = await db.query(
          'menu_items',
          where: 'id = ?',
          whereArgs: [widget.id],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final i = rows.first;
          _name.text = (i['name'] as String?) ?? '';
          _sku.text = (i['sku'] as String?) ?? '';
          _price.text = ((i['price_aed'] as num?) ?? 0).toString();
          _type = (i['type'] as String?) ?? 'other';
          _categoryId = (i['category_id'] as String?);
          _isActive = (i['is_active'] as int? ?? 1) == 1;
        }
      } else {
        // default
        _price.text = '0';
      }

      if (_categoryId == null && _categories.isNotEmpty) {
        _categoryId = _categories.first['id'] as String?;
      }

      if (!mounted) return;
      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _initializing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load item/category data: $e')),
      );
      context.pop();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name is required')),
      );
      return;
    }

    final price = double.tryParse(_price.text.trim());
    if (price == null || price < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Price must be a valid number ≥ 0')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final db = await _db.db;
      final now = nowMs();

      final data = <String, Object?>{
        'name': _name.text.trim(),
        'sku': _sku.text.trim().isEmpty ? null : _sku.text.trim(),
        'price_aed': price,
        'type': _type ?? 'other',
        'category_id': _categoryId,
        'is_active': _isActive ? 1 : 0,
        'updated_at': now,
      };

      if (widget.id == null) {
        data['id'] = _uuid.v4();
        data['created_at'] = now;
        await db.insert('menu_items', data);
      } else {
        await db.update(
          'menu_items',
          data,
          where: 'id = ?',
          whereArgs: [widget.id],
        );
      }

      if (!mounted) return;
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.id != null;

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit Item' : 'New Item')),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final bottomInset = MediaQuery.of(context).viewInsets.bottom;
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    16 + bottomInset,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 520,
                        minHeight: constraints.maxHeight - bottomInset,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: _name,
                            decoration: const InputDecoration(
                              labelText: 'Name *',
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _sku,
                            decoration: const InputDecoration(
                              labelText: 'SKU (optional)',
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _price,
                            keyboardType: TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Price (AED) *',
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Type
                          DropdownButtonFormField<String>(
                            value: _type,
                            decoration: const InputDecoration(
                              labelText: 'Type',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'game',
                                child: Text('Game'),
                              ),
                              DropdownMenuItem(
                                value: 'food',
                                child: Text('Food'),
                              ),
                              DropdownMenuItem(
                                value: 'drink',
                                child: Text('Drink'),
                              ),
                              DropdownMenuItem(
                                value: 'other',
                                child: Text('Other'),
                              ),
                            ],
                            onChanged: (v) => setState(() => _type = v),
                          ),
                          const SizedBox(height: 8),

                          // Category
                          DropdownButtonFormField<String>(
                            value: _categoryId,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                            ),
                            items: [
                              for (final c in _categories)
                                DropdownMenuItem(
                                  value: c['id'] as String,
                                  child: Text(
                                    (c['name'] as String?) ?? '',
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _categoryId = v),
                          ),
                          const SizedBox(height: 8),

                          SwitchListTile(
                            title: const Text('Active'),
                            value: _isActive,
                            onChanged: (v) => setState(() => _isActive = v),
                          ),
                          const SizedBox(height: 16),

                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed:
                                      _saving ? null : () => context.pop(),
                                  child: const Text('Cancel'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  onPressed: _saving ? null : _save,
                                  child: Text(editing ? 'Save' : 'Create'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
