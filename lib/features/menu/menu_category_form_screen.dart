import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/db.dart';
import '../../core/time.dart';

class MenuCategoryFormScreen extends StatefulWidget {
  final String? id;
  const MenuCategoryFormScreen({super.key, this.id});

  @override
  State<MenuCategoryFormScreen> createState() =>
      _MenuCategoryFormScreenState();
}

class _MenuCategoryFormScreenState extends State<MenuCategoryFormScreen> {
  final _db = AppDb();
  final _uuid = const Uuid();

  final _name = TextEditingController();
  final _sortOrder = TextEditingController();

  bool _initializing = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadIfEditing();
  }

  Future<void> _loadIfEditing() async {
    if (widget.id == null) {
      _sortOrder.text = '0';
      setState(() => _initializing = false);
      return;
    }

    try {
      final db = await _db.db;
      final rows = await db.query(
        'menu_categories',
        where: 'id = ?',
        whereArgs: [widget.id],
        limit: 1,
      );
      if (!mounted) return;
      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Category not found')),
        );
        context.pop();
        return;
      }
      final c = rows.first;
      _name.text = (c['name'] as String?) ?? '';
      _sortOrder.text = ((c['sort_order'] as int?) ?? 0).toString();
      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _initializing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load category: $e')),
      );
      context.pop();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name is required')),
      );
      return;
    }

    final sort = int.tryParse(_sortOrder.text.trim());
    if (sort == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sort order must be a number')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final db = await _db.db;
      final now = nowMs();

      if (widget.id == null) {
        await db.insert('menu_categories', {
          'id': _uuid.v4(),
          'name': _name.text.trim(),
          'sort_order': sort,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update(
          'menu_categories',
          {
            'name': _name.text.trim(),
            'sort_order': sort,
            'updated_at': now,
          },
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
      appBar:
          AppBar(title: Text(editing ? 'Edit Category' : 'New Category')),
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
                        maxWidth: 480,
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
                            controller: _sortOrder,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Sort Order',
                            ),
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
