import 'package:flutter/material.dart';
import '../../core/db.dart';
import '../../data/repositories/payments_repo.dart';
import '../payments/payment_sheet_split.dart';
import 'session_details_sheet.dart';
import '../sessions/session_items_sheet.dart';

class SessionsListScreen extends StatefulWidget {
  const SessionsListScreen({super.key});
  @override
  State<SessionsListScreen> createState() => _SessionsListScreenState();
}

class _SessionsListScreenState extends State<SessionsListScreen> {
  final _db = AppDb();
  final _payRepo = PaymentsRepo();

  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  final List<String> _statuses = const ['all', 'running', 'ended', 'paid', 'overdue'];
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

      /// ✨ JOIN with tables + customers to get table + customer info
      final rows = await db.rawQuery('''
        SELECT
          s.*,
          t.table_number AS table_number,
          t.name         AS table_name,
          c.name         AS customer_name
        FROM sessions s
        LEFT JOIN tables    t ON t.id = s.table_id
        LEFT JOIN customers c ON c.id = s.customer_id
        ORDER BY s.started_at DESC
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
        SnackBar(content: Text('Failed to load sessions: $e')),
      );
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_status == 'all') return _rows;
    return _rows.where((s) => (s['status'] as String?) == _status).toList();
  }

  String _fmtTs(int? ms) {
    if (ms == null) return '-';
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString();
  }

  /// Status → Color + Icon
  Icon _statusIcon(String status) {
    switch (status) {
      case 'running':
        return const Icon(Icons.play_circle_fill, color: Colors.green, size: 28);
      case 'ended':
        return const Icon(Icons.stop_circle, color: Colors.orange, size: 28);
      case 'paid':
        return const Icon(Icons.check_circle, color: Colors.blue, size: 28);
      case 'overdue':
        return const Icon(Icons.error, color: Colors.red, size: 28);
      default:
        return const Icon(Icons.help, color: Colors.grey, size: 28);
    }
  }

  Widget _statusChip(String status) {
    Color bg;
    Color fg = Colors.black87;
    switch (status) {
      case 'running':
        bg = Colors.lightGreen.shade200;
        break;
      case 'ended':
        bg = Colors.orange.shade200;
        break;
      case 'paid':
        bg = Colors.blue.shade300;
        fg = Colors.white;
        break;
      case 'overdue':
        bg = Colors.red.shade300;
        fg = Colors.white;
        break;
      default:
        bg = Colors.grey.shade300;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w700),
      ),
    );
  }

  Future<void> _showFilterDialog() async {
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
                  'Filter by Status',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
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
                        setState(() => _status = tempStatus);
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
                      Center(child: Text('No sessions found')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final s = _filtered[i];
                      final status = (s['status'] as String?) ?? '';
                      final total = (s['total_aed'] as num?)?.toDouble() ?? 0.0;
                      final rate =
                          (s['rate_aed_per_hr'] as num?)?.toStringAsFixed(2) ??
                              '-';

                      /// Actual Table Number (fallback if missing)
                      final int? tableNo = s['table_number'] as int?;
                      final String tableLabel =
                          tableNo != null ? 'T$tableNo' : '?';

                      /// Visible title
                      final tableName = (s['table_name'] as String?) ?? '';
                      final title = tableName.isEmpty
                          ? 'Table $tableLabel'
                          : '$tableName ($tableLabel)';
                      final customerName =
                          (s['customer_name'] as String?) ?? '';

                      return ListTile(
                        onTap: () => _openDetails(s),
                        leading: _statusIcon(status),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _statusChip(status),
                          ],
                        ),
                        subtitle: Text(
                          'Customer: ${customerName.isEmpty ? '-' : customerName}\n'
                          'Rate: AED $rate/hr\n',
                          // 'Start: ${_fmtTs(s['started_at'] as int?)}\n'
                          // 'End:   ${_fmtTs(s['ended_at'] as int?)}',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            /// Items icon ONLY for running sessions
                            if (status == 'running')
                              IconButton(
                                tooltip: 'Items',
                                icon: const Icon(Icons.list_alt),
                                onPressed: () async {
                                  final sessionId = s['id'] as String;
                                  await showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => SessionItemsEditorSheet(
                                      sessionId: sessionId,
                                    ),
                                  );

                                  await _load();
                                },
                              ),

                            if (total > 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  'AED ${total.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),

                            /// Show "Pay" icon only for ended/unpaid sessions
                            if (status == 'ended')
                              IconButton(
                                tooltip: 'Settle Payment',
                                icon: const Icon(
                                  Icons.payments,
                                  color: Colors.orange,
                                ),
                                onPressed: () async {
                                  final sessionId = s['id'] as String;
                                  final paid =
                                      await _payRepo.getPaidSum(sessionId);
                                  final remaining =
                                      (total - paid).clamp(0, double.infinity);

                                  if (remaining <= 1e-6) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Already fully paid'),
                                        ),
                                      );
                                    }
                                    return;
                                  }

                                  final ok =
                                      await showModalBottomSheet<bool>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => PaymentSheetSplit(
                                      sessionId: sessionId,
                                      total: total,
                                      alreadyPaid: paid,
                                      staffUserId: 'u-admin-1',
                                    ),
                                  );

                                  if (ok == true && mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Payment settled. AED ${total.toStringAsFixed(2)}',
                                        ),
                                      ),
                                    );
                                    await _load();
                                  }
                                },
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          );

    return Scaffold(
      appBar: AppBar(
        title: Text('Sessions (${_status.toUpperCase()})'),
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

  Future<void> _openDetails(Map<String, dynamic> sessionRow) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SessionDetailsSheet(
        session: sessionRow,
      ),
    );
  }
}
