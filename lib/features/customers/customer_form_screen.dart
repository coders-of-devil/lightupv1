import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';
import 'package:go_router/go_router.dart';

class CustomerFormScreen extends StatefulWidget {
  final String? id;
  const CustomerFormScreen({super.key, this.id});

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _db = AppDb();
  final _uuid = const Uuid();

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _notes = TextEditingController();

  bool _initializing = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadIfEditing();
  }

  Future<void> _loadIfEditing() async {
    if (widget.id == null) {
      setState(() => _initializing = false);
      return;
    }

    try {
      final db = await _db.db;
      final rows = await db.query(
        'customers',
        where: 'id = ?',
        whereArgs: [widget.id],
        limit: 1,
      );
      if (!mounted) return;
      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Customer not found')),
        );
        context.pop();
        return;
      }
      final c = rows.first;
      _name.text = (c['name'] as String?) ?? '';
      _phone.text = (c['phone'] as String?) ?? '';
      _email.text = (c['email'] as String?) ?? '';
      _notes.text = (c['notes'] as String?) ?? '';

      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _initializing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load customer: $e')),
      );
      context.pop();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name is required')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final db = await _db.db;
      final now = nowMs();

      if (widget.id == null) {
        await db.insert('customers', {
          'id': _uuid.v4(),
          'name': _name.text.trim(),
          'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
          'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update(
          'customers',
          {
            'name': _name.text.trim(),
            'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
            'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
            'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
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
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.id != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit Customer' : 'New Customer')),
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
                        // Let content expand at least to full height so
                        // buttons stay near bottom on large screens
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
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone',
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notes,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Notes',
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed:
                                      _loading ? null : () => context.pop(),
                                  child: const Text('Cancel'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  onPressed: _loading ? null : _save,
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
