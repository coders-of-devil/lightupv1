import 'package:flutter/material.dart';
import '../../core/db.dart';

class PaymentsListScreen extends StatefulWidget {
  const PaymentsListScreen({super.key});
  @override
  State<PaymentsListScreen> createState() => _PaymentsListScreenState();
}

class _PaymentsListScreenState extends State<PaymentsListScreen> {
  final _db = AppDb();
  bool _loading = true;
  List<Map<String, dynamic>> _rows = [];

  final _methods = const ['all', 'cash', 'card', 'upi', 'other'];
  final _statuses = const ['all', 'paid', 'pending', 'failed', 'refunded'];
  String _method = 'all';
  String _status = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final db = await _db.db;

      // 🔗 JOIN payments -> sessions -> tables
      final rows = await db.rawQuery('''
        SELECT
          p.*,
          s.status        AS session_status,
          s.started_at    AS session_started_at,
          s.ended_at      AS session_ended_at,
          t.table_number  AS table_number,
          t.name          AS table_name
        FROM payments p
        LEFT JOIN sessions s ON s.id = p.session_id
        LEFT JOIN tables   t ON t.id = s.table_id
        ORDER BY p.paid_at DESC
        LIMIT 500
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
        SnackBar(content: Text('Failed to load payments: $e')),
      );
    }
  }

  List<Map<String, dynamic>> get _filtered {
    return _rows.where((p) {
      final m = (p['method'] as String?) ?? '';
      final s = (p['status'] as String?) ?? '';
      final okM = _method == 'all' || m == _method;
      final okS = _status == 'all' || s == _status;
      return okM && okS;
    }).toList();
  }

  String _fmtTs(int? ms) {
    if (ms == null) return '-';
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString();
  }

  Color _methodColor(String method) {
    switch (method.toLowerCase()) {
      case 'cash':
        return Colors.green;
      case 'card':
        return Colors.blue;
      case 'upi':
        return Colors.purple;
      case 'other':
        return Colors.grey;
      default:
        return Colors.indigo;
    }
  }

  IconData _methodIcon(String method) {
    switch (method.toLowerCase()) {
      case 'cash':
        return Icons.payments;
      case 'card':
        return Icons.credit_card;
      case 'upi':
        return Icons.qr_code_2;
      case 'other':
        return Icons.account_balance_wallet;
      default:
        return Icons.receipt_long;
    }
  }

  Future<void> _showFilterDialog() async {
    String tempMethod = _method;
    String tempStatus = _status;

    await showModalBottomSheet(
      context: context,
      useRootNavigator: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Filter Payments',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Method',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: _methods.map((m) {
                    final selected = tempMethod == m;
                    return ChoiceChip(
                      label: Text(m.toUpperCase()),
                      selected: selected,
                      onSelected: (_) => setStateDialog(() => tempMethod = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Status',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: _statuses.map((s) {
                    final selected = tempStatus == s;
                    return ChoiceChip(
                      label: Text(s.toUpperCase()),
                      selected: selected,
                      onSelected: (_) => setStateDialog(() => tempStatus = s),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        setState(() {
                          _method = tempMethod;
                          _status = tempStatus;
                        });
                      },
                      child: const Text('Apply'),
                    ),
                  ],
                )
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _load,
            child: _filtered.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 160),
                      Center(child: Text('No payments found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final p = _filtered[i];

                      final amt = (p['amount_aed'] as num).toStringAsFixed(2);
                      final methodRaw = (p['method'] as String?) ?? '';
                      final method = methodRaw.toUpperCase();
                      final status = ((p['status'] as String?) ?? '').toUpperCase();
                      final ref = (p['reference'] as String?) ?? '';

                      final methodColor = _methodColor(methodRaw);

                      // Session + Table details
                      final int? tableNo = p['table_number'] as int?;
                      final String tableLabel =
                          tableNo != null ? 'Table T$tableNo' : 'Table -';

                      final String tableName = (p['table_name'] as String?) ?? '';
                      final String tableText = tableName.isEmpty
                          ? tableLabel
                          : '$tableName (T$tableNo)';

                      final String sessionStatus =
                          (p['session_status'] as String?) ?? '';

                      final int? sessionStart = p['session_started_at'] as int?;
                      final int? sessionEnd = p['session_ended_at'] as int?;

                      final sessionLine =
                          'Session: ${_fmtTs(sessionStart)} → ${_fmtTs(sessionEnd)}'
                              .trim();

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: methodColor.withOpacity(0.15),
                          child: Icon(
                            _methodIcon(methodRaw),
                            color: methodColor,
                          ),
                        ),
                        title: Text(
                          'AED $amt • $method',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '$tableText\n'
                          '$sessionLine\n'
                          'Session Status: ${sessionStatus.isEmpty ? '-' : sessionStatus.toUpperCase()}\n'
                          'Payment Status: $status • ${_fmtTs(p['paid_at'] as int?)}\n'
                          'Ref: ${ref.isEmpty ? '-' : ref}',
                        ),
                        isThreeLine: true,
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: Text('Payments ($_method / $_status)'),
        actions: [
          IconButton(
            tooltip: 'Filter',
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterDialog,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: body,
    );
  }
}
