import 'package:flutter/material.dart';

import '../../core/db.dart';
import '../../core/time.dart';
import 'bill_preview_sheet.dart'; // ⬅️ for printing

class SessionDetailsSheet extends StatefulWidget {
  final Map<String, dynamic> session;

  const SessionDetailsSheet({
    super.key,
    required this.session,
  });

  @override
  State<SessionDetailsSheet> createState() => _SessionDetailsSheetState();
}

class _SessionDetailsSheetState extends State<SessionDetailsSheet> {
  final _db = AppDb();

  Map<String, dynamic>? _s;
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    final db = await _db.db;

    // Reload latest session row (with table info)
    final sessionRows = await db.rawQuery('''
      SELECT 
        s.*,
        t.table_number AS table_number,
        t.name         AS table_name
      FROM sessions s
      LEFT JOIN tables t ON t.id = s.table_id
      WHERE s.id = ?
      LIMIT 1
    ''', [widget.session['id']]);

    final pays = await db.query(
      'payments',
      where: 'session_id = ?',
      whereArgs: [widget.session['id']],
      orderBy: 'paid_at DESC',
    );

    // Load consumed items for this session
    final itemsRows = await db.rawQuery('''
      SELECT 
        si.id,
        si.qty,
        si.unit_price_aed,
        COALESCE(si.line_total_aed, (si.qty * si.unit_price_aed)) AS line_total_aed,
        mi.name AS item_name,
        mi.sku  AS item_sku,
        mi.type AS item_type
      FROM session_items si
      JOIN menu_items mi ON mi.id = si.menu_item_id
      WHERE si.session_id = ?
      ORDER BY si.created_at ASC
    ''', [widget.session['id']]);

    if (!mounted) return;
    setState(() {
      _s = sessionRows.isNotEmpty ? sessionRows.first : widget.session;
      _payments = pays;
      _items = itemsRows;
      _loading = false;
    });
  }

  String _fmt(int? ms) {
    if (ms == null) return '-';
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString();
  }

  Duration _calcDuration(Map<String, dynamic> s) {
    final st = s['started_at'] as int?;
    final en = s['ended_at'] as int?;
    if (st == null) return Duration.zero;

    final start = DateTime.fromMillisecondsSinceEpoch(st);
    final end =
        en == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(en);
    return end.difference(start);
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

  String _detailItemSubtitle(Map<String, dynamic> row) {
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

  double _applyRounding(double value, String rule) {
    double step;
    switch (rule) {
      case 'nearest_0_25':
        step = 0.25;
        break;
      case 'nearest_0_5':
        step = 0.5;
        break;
      case 'nearest_1_0':
        step = 1.0;
        break;
      case 'none':
      default:
        return double.parse(value.toStringAsFixed(2));
    }
    final rounded = (value / step).roundToDouble() * step;
    return double.parse(rounded.toStringAsFixed(2));
  }

  Future<void> _printBill() async {
    if (_s == null) return;
    final session = _s!;
    final db = await _db.db;
    final sessionId = session['id'] as String;

    // 1) Time-based calculation: from started_at to ended_at (or now if running)
    final startedMs = session['started_at'] as int?;
    if (startedMs == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session has no start time.')),
      );
      return;
    }

    final started = DateTime.fromMillisecondsSinceEpoch(startedMs);
    final endMs = (session['ended_at'] as int?) ?? nowMs();
    final minutes =
        (((endMs - started.millisecondsSinceEpoch) + 59999) / 60000).ceil();

    final rate = _asDouble(session['rate_aed_per_hr']);
    final timeSubtotal = (minutes / 60.0) * rate;

    // 2) Settings (rounding + tax)
    final settingsRows = await db.query(
      'settings',
      where: 'id = 1',
      limit: 1,
    );
    final settings =
        settingsRows.isNotEmpty ? settingsRows.first : <String, Object?>{};

    final String roundingRule =
        (settings['rounding_rule'] as String?) ?? 'none';
    final double taxPercent =
        (settings['tax_percent'] is num) ? (settings['tax_percent'] as num).toDouble() : 0.0;

    // 3) Items subtotal and rows for this session (alias total_aed for BillPreviewSheet)
    final itemsSumRow = await db.rawQuery(
      'SELECT COALESCE(SUM(qty * unit_price_aed), 0) AS items_total FROM session_items WHERE session_id = ?',
      [sessionId],
    );
    final itemsTotal =
        (itemsSumRow.first['items_total'] as num?)?.toDouble() ?? 0.0;

    final itemRows = await db.rawQuery('''
      SELECT si.id,
             si.qty,
             si.unit_price_aed,
             (si.qty * si.unit_price_aed) AS total_aed,
             mi.name AS item_name
      FROM session_items si
      JOIN menu_items mi ON mi.id = si.menu_item_id
      WHERE si.session_id = ?
      ORDER BY si.created_at ASC
    ''', [sessionId]);

    // 4) Combine time + items, apply rounding + tax
    double roundedSubtotal;
    double taxAmount;
    double grandTotal;

    final storedSubtotal = _asDouble(session['subtotal_aed']);
    final storedTotal = _asDouble(session['total_aed']);

    if (storedSubtotal > 0 && storedTotal > 0) {
      // Use persisted values when available (ended sessions)
      roundedSubtotal = storedSubtotal;
      grandTotal = storedTotal;
      taxAmount = double.parse(
        (roundedSubtotal * (taxPercent / 100.0)).toStringAsFixed(2),
      );
    } else {
      // Live computation for running sessions
      final rawSubtotal = timeSubtotal + itemsTotal;
      roundedSubtotal = _applyRounding(rawSubtotal, roundingRule);
      taxAmount = double.parse(
        (roundedSubtotal * (taxPercent / 100.0)).toStringAsFixed(2),
      );
      grandTotal = double.parse(
        (roundedSubtotal + taxAmount).toStringAsFixed(2),
      );
    }

    // 5) Minimal table row for header in BillPreviewSheet
    final tableRow = {
      'id': session['table_id'],
      'table_number': session['table_number'],
      'name': session['table_name'],
    };

    // 6) Show Bill Preview sheet
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BillPreviewSheet(
        session: session,
        tableRow: tableRow,
        minutes: minutes,
        ratePerHour: rate,
        timeSubtotal: double.parse(timeSubtotal.toStringAsFixed(2)),
        itemRows: itemRows,
        itemsTotal: double.parse(itemsTotal.toStringAsFixed(2)),
        roundingTaxPercent: taxPercent,
        roundingRule: roundingRule,
        roundedSubtotal: double.parse(roundedSubtotal.toStringAsFixed(2)),
        taxAmount: double.parse(taxAmount.toStringAsFixed(2)),
        grandTotal: double.parse(grandTotal.toStringAsFixed(2)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _s == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final s = _s!;
    final status = (s['status'] as String?) ?? '';

    // Table info
    final int? tableNo = s['table_number'] as int?;
    final String tableLabel =
        tableNo != null ? 'T$tableNo' : (s['table_id'] as String? ?? '-');
    final tableName = (s['table_name'] as String?) ?? '';
    final tableTitle =
        tableName.isEmpty ? 'Table $tableLabel' : '$tableName ($tableLabel)';

    // Amounts stored on the session
    final total = (s['total_aed'] as num?)?.toDouble() ?? 0.0;
    final subtotal = (s['subtotal_aed'] as num?)?.toDouble() ?? 0.0;
    final rate = (s['rate_aed_per_hr'] as num?)?.toDouble() ?? 0.0;

    final paid = _payments.fold<double>(
      0,
      (sum, p) => sum + (p['amount_aed'] as num).toDouble(),
    );
    final remaining = (total - paid).clamp(0, double.infinity);

    // Items total from the list
    final itemsTotal = _items.fold<double>(
      0.0,
      (sum, row) => sum + _asDouble(row['line_total_aed']),
    );

    // Duration
    final dur = _calcDuration(s);
    final h = dur.inHours;
    final m = dur.inMinutes % 60;
    final durationTxt = '$h hr $m min';

    String settlementLabel;
    if (total <= 0) {
      settlementLabel = 'No billing yet';
    } else if (paid <= 0) {
      settlementLabel = 'Unpaid';
    } else if ((total - paid).abs() < 0.01) {
      settlementLabel = 'Fully Paid';
    } else {
      settlementLabel = 'Partially Paid';
    }

    final Color statusColor = _statusColor(status);

    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        top: 12,
        left: 12,
        right: 12,
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            // drag handle
            Container(
              width: 60,
              height: 5,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(3),
              ),
            ),

            // HEADER
            Text(
              'Session Details',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                // LEFT side: Table name + number
                Expanded(
                  child: Text(
                    tableTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                // 🖨 Print button (replaces Items button)
                IconButton(
                  tooltip: 'Print Bill',
                  icon: const Icon(Icons.print),
                  onPressed: _printBill,
                ),

                // RIGHT side: Status chip
                Chip(
                  label: Text(
                    status.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: statusColor,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // SECTION 1: Session info
            _section(
              'Session Info',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _row('Status', status),
                  _row('Started', _fmt(s['started_at'] as int?)),
                  _row('Ended', _fmt(s['ended_at'] as int?)),
                  _row('Duration', durationTxt),
                  _row('Rate/hr', 'AED ${rate.toStringAsFixed(2)}'),
                  _row('Subtotal', 'AED ${subtotal.toStringAsFixed(2)}'),
                  _row('Total', 'AED ${total.toStringAsFixed(2)}'),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // SECTION 1.5: Items consumed
            _section(
              'Items (AED ${itemsTotal.toStringAsFixed(2)})',
              _items.isEmpty
                  ? const Text(
                      'No items added for this session.',
                      style: TextStyle(color: Colors.black87),
                    )
                  : Column(
                      children: _items.map((row) {
                        return ListTile(
                          dense: false,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            (row['item_name'] as String?) ?? '',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                          subtitle: Text(
                            _detailItemSubtitle(row),
                            style: const TextStyle(color: Colors.black87),
                          ),
                        );
                      }).toList(),
                    ),
            ),

            const SizedBox(height: 12),

            // SECTION 2: Payment summary
            _section(
              'Payment Summary',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _row('Settlement', settlementLabel),
                  _row('Total Amount', 'AED ${total.toStringAsFixed(2)}'),
                  _row('Paid', 'AED ${paid.toStringAsFixed(2)}'),
                  _row('Remaining', 'AED ${remaining.toStringAsFixed(2)}'),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // SECTION 3: Payment list
            if (_payments.isNotEmpty)
              _section(
                'Payments',
                Column(
                  children: _payments.map((p) {
                    final amt =
                        (p['amount_aed'] as num).toStringAsFixed(2);
                    final method =
                        ((p['method'] as String?) ?? '').toUpperCase();
                    final ref = (p['reference'] as String?) ?? '';
                    final paidAt = _fmt(p['paid_at'] as int?);
                    final statusP =
                        ((p['status'] as String?) ?? '').toUpperCase();

                    return ListTile(
                      dense: false,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.indigo.shade600,
                        child:
                            const Icon(Icons.payment, color: Colors.white),
                      ),
                      title: Text(
                        'AED $amt • $method',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        'Status: $statusP\n'
                        'Paid at: $paidAt\n'
                        'Ref: ${ref.isEmpty ? '-' : ref}',
                        style: const TextStyle(color: Colors.black87),
                      ),
                      isThreeLine: true,
                    );
                  }).toList(),
                ),
              )
            else
              _section(
                'Payments',
                const Text(
                  'No payments recorded for this session.',
                  style: TextStyle(color: Colors.black87),
                ),
              ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'running':
        return Colors.green.shade700;
      case 'ended':
        return Colors.orange.shade700;
      case 'paid':
        return Colors.blue.shade700;
      case 'overdue':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  Widget _section(String title, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade200, // a bit darker for better contrast
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              softWrap: true,
              style: const TextStyle(color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}
