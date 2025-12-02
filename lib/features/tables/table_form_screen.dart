import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';
import '../../data/repositories/tables_repo.dart';
import '../dashboard/dashboard_providers.dart'; 

class TableFormScreen extends StatefulWidget {
  final String? id;
  const TableFormScreen({super.key, this.id});
  @override
  State<TableFormScreen> createState() => _TableFormScreenState();
}

class _TableFormScreenState extends State<TableFormScreen> {
  final _repo = TablesRepo();
  final _uuid = const Uuid();
  final _name = TextEditingController();
  final _number = TextEditingController();
  final _relay = TextEditingController();
  final _rate  = TextEditingController();
  bool _loading = false;
  bool _initializing = true;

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
    final db = await AppDb().db;
    final rows = await db.query('tables', where: 'id=?', whereArgs: [widget.id]);
    if (rows.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Table not found')),
        );
        context.pop(false);
      }
      return;
    }
    final r = rows.first;
    _name.text   = (r['name'] as String?) ?? '';
    _number.text = (r['table_number'] as int).toString();
    _relay.text  = (r['relay_channel'] as int).toString();
    _rate.text   = (r['base_rate_aed'] as num).toString();
    setState(() => _initializing = false);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.id != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit Table' : 'New Table')),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name (optional)')),
                    const SizedBox(height: 8),
                    TextField(controller: _number, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Table Number')),
                    const SizedBox(height: 8),
                    TextField(controller: _relay, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Relay Channel (1..64)')),
                    const SizedBox(height: 8),
                    TextField(controller: _rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Base Rate (AED/hr)')),
                    const SizedBox(height: 16),
                    Row(children: [
                      OutlinedButton(
                        onPressed: _loading ? null : () => context.pop(false),
                        child: const Text('Cancel'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _loading ? null : _save,
                        child: _loading
                            ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Save'),
                      )
                    ])
                  ]),
                ),
              ),
            ),
    );
  }

  Future<void> _save() async {
    final n = int.tryParse(_number.text);
    final r = int.tryParse(_relay.text);
    final rate = double.tryParse(_rate.text);
    if (n == null || r == null || rate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid numbers for table, relay, and rate')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await _repo.upsert(
        id: widget.id ?? _uuid.v4(),
        tableNumber: n,
        relayChannel: r,
        baseRateAed: rate,
        name: _name.text.isEmpty ? null : _name.text,
        now: nowMs(),
      );
      if (!mounted) return;
      bumpTablesTick(context);
      context.pop(true); // tell caller to refresh
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}
