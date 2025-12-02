import 'package:flutter/material.dart';
import '../../core/db.dart';
import '../../core/time.dart';
import 'package:sqflite/sqflite.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _db = AppDb();
  final _currency = TextEditingController(text: 'AED');
  final _timezone = TextEditingController(text: 'Asia/Dubai');
  final _tax = TextEditingController(text: '0');
  String _rounding = 'none';
  final _presets = TextEditingController(text: '30,60,90');
  final _grace = TextEditingController(text: '5');

  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final db = await _db.db;
    final rows = await db.query('settings', where: 'id=1');
    if (rows.isNotEmpty) {
      final s = rows.first;
      _currency.text = (s['currency_code'] as String?) ?? 'AED';
      _timezone.text = (s['timezone'] as String?) ?? 'Asia/Dubai';
      _tax.text = ((s['tax_percent'] as num?) ?? 0).toString();
      _rounding = (s['rounding_rule'] as String?) ?? 'none';
      _presets.text = (s['default_presets'] as String?) ?? '30,60,90';
      _grace.text = ((s['overdue_grace_min'] as num?) ?? 5).toString();

    }
    setState(()=> _loading=false);
  }

  Future<void> _save() async {
    final db = await _db.db;
    final now = nowMs();
    await db.insert('settings', {
      'id': 1,
      'currency_code': _currency.text,
      'timezone': _timezone.text,
      'tax_percent': double.tryParse(_tax.text) ?? 0,
      'rounding_rule': _rounding,
      'default_presets': _presets.text,
      'overdue_grace_min': int.tryParse(_grace.text) ?? 5,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    await db.update('settings', {
      'currency_code': _currency.text,
      'timezone': _timezone.text,
      'tax_percent': double.tryParse(_tax.text) ?? 0,
      'rounding_rule': _rounding,
      'default_presets': _presets.text,
      'overdue_grace_min': int.tryParse(_grace.text) ?? 5,
      'updated_at': now,
    }, where: 'id=1');

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextField(controller: _currency, decoration: const InputDecoration(labelText: 'Currency code')),
              const SizedBox(height:8),
              TextField(controller: _timezone, decoration: const InputDecoration(labelText: 'Timezone')),
              const SizedBox(height:8),
              TextField(controller: _tax, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Tax %')),
              const SizedBox(height:8),
              DropdownButtonFormField<String>(
                value: _rounding,
                items: const ['none','nearest_0_25','nearest_0_5','nearest_1_0'].map((e)=>DropdownMenuItem(value:e, child: Text(e))).toList(),
                onChanged: (v)=> setState(()=> _rounding = v ?? 'none'),
                decoration: const InputDecoration(labelText: 'Rounding'),
              ),
              const SizedBox(height:8),
              TextField(controller: _presets, decoration: const InputDecoration(labelText: 'Default presets (CSV minutes)')),
              const SizedBox(height:8),
              TextField(controller: _grace, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Overdue grace (min)')),
              const SizedBox(height:16),
              FilledButton(onPressed: _save, child: const Text('Save')),
            ]),
          ),
        ),
      ),
    );
  }
}
