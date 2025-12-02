import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dashboard/dashboard_providers.dart';
import '../dashboard/table_card.dart';
import '../../data/repositories/sessions_repo.dart';
import '../../core/time.dart';
import '../payments/payment_sheet.dart';
import '../../core/db.dart';
import '../sessions/bill_preview_sheet.dart';

class LiveTablesScreen extends ConsumerStatefulWidget {
  const LiveTablesScreen({super.key});

  @override
  ConsumerState<LiveTablesScreen> createState() => _LiveTablesScreenState();
}

class _LiveTablesScreenState extends ConsumerState<LiveTablesScreen> {
  Future<void> _refreshTables() async {
    ref.invalidate(tablesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final tablesAsync = ref.watch(tablesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Tables'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshTables,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshTables,
        child: tablesAsync.when(
          data: (rows) {
            if (rows.isEmpty) {
              // Keep it scrollable for pull-to-refresh
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: const [
                  SizedBox(
                    height: 200,
                    child: Center(
                      child: Text('No tables configured yet.'),
                    ),
                  ),
                ],
              );
            }

            // Responsive grid
            return LayoutBuilder(
              builder: (ctx, c) {
                final w = c.maxWidth;
                int cols = 2;
                if (w > 600) cols = 3;
                if (w > 900) cols = 4;
                if (w > 1200) cols = 6;

                return GridView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(12),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.1,
                  ),
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    return TableCard(
                      row: r,
                      onStart: () => _startSession(context, r),
                      onEnd: () => _endSession(context, r),
                    );
                  },
                );
              },
            );
          },
          loading: () => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(
                height: 300,
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: 300,
                child: Center(child: Text('Error: $e')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startSession(
      BuildContext context, Map<String, dynamic> tableRow) async {
    final repo = SessionsRepo();
    final active = await repo.getActiveForTable(tableRow['id'] as String);
    if (active != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session already running.')),
      );
      return;
    }

    // 🔹 Ask user to pick a customer
    final customerId = await _pickCustomerForSession(context);
    if (customerId == null) {
      // User cancelled dialog or no customers configured; do not start session
      return;
    }

    final rate = (tableRow['base_rate_aed'] as num).toDouble();
    await repo.start(
      tableId: tableRow['id'] as String,
      staffUserId: 'u-admin-1', // TODO: replace with logged-in user id
      rateAedPerHr: rate,
      customerId: customerId, // 🔹 Link session to customer
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session started')),
      );
      // 🔄 Refresh tables after starting a session
      await _refreshTables();
    }
  }

  Future<void> _endSession(
      BuildContext context, Map<String, dynamic> tableRow) async {
    final repo = SessionsRepo();
    final active = await repo.getActiveForTable(tableRow['id'] as String);
    if (active == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active session.')),
      );
      return;
    }

    final sessionId = active['id'] as String;

    // 1) Calculate minutes & base time subtotal (table time)
    final started = DateTime.fromMillisecondsSinceEpoch(
      active['started_at'] as int,
    );
    final minutes =
        (((nowMs() - started.millisecondsSinceEpoch) + 59999) / 60000).ceil();
    final rate = (active['rate_aed_per_hr'] as num).toDouble();
    final timeSubtotal = (minutes / 60.0) * rate; // before rounding/tax

    // 2) Load settings + items total+rows from DB
    final db = await AppDb().db;

    // 2a) Settings (rounding + tax)
    final s = (await db.query('settings', where: 'id=1')).firstOrNull ?? {};
    final String roundingRule =
        (s['rounding_rule'] as String?) ??
            'none'; // none|nearest_0_25|nearest_0_5|nearest_1_0
    final double taxPercent =
        (s['tax_percent'] is num) ? (s['tax_percent'] as num).toDouble() : 0.0;

    // 2b) Items subtotal for this session (NO total_aed column dependency)
    final itemsRow = await db.rawQuery(
      'SELECT COALESCE(SUM(qty * unit_price_aed), 0) AS items_total FROM session_items WHERE session_id = ?',
      [sessionId],
    );
    final itemsTotal =
        (itemsRow.first['items_total'] as num?)?.toDouble() ?? 0.0;

    // 2c) Actual item rows for preview (compute total as alias)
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

    // 3) Combine time + items, then apply rounding + tax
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

    final rawSubtotal = timeSubtotal + itemsTotal; // pre-round, pre-tax
    final roundedSubtotal = _applyRounding(rawSubtotal, roundingRule);
    final taxAmount = roundedSubtotal * (taxPercent / 100.0);
    final grandTotal = double.parse(
      (roundedSubtotal + taxAmount).toStringAsFixed(2),
    );

    // 4) Show Bill Preview sheet (with Print & Continue)
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BillPreviewSheet(
        session: active,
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
        grandTotal: grandTotal,
      ),
    );

    if (confirmed != true) {
      // User backed out; do not end session.
      return;
    }

    // 5) End the session (persist amounts - subtotal includes time + items)
    await repo.end(
      sessionId: sessionId,
      subtotal: double.parse(roundedSubtotal.toStringAsFixed(2)),
      total: grandTotal,
    );

    // 6) Ask for payment
    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: PaymentSheet(
          sessionId: sessionId,
          total: grandTotal,
          staffUserId: 'u-admin-1', // TODO: use logged-in user id
        ),
      ),
    );

    if (!mounted) return;

    if (paid == true) {
      await repo.markPaid(sessionId: sessionId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Paid. Total AED ${grandTotal.toStringAsFixed(2)}'),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ended. Total AED ${grandTotal.toStringAsFixed(2)} (not paid)',
          ),
        ),
      );
    }

    // 🔄 Refresh tables after ending a session (paid or not)
    await _refreshTables();
  }
}

/// Customer picker inside an AlertDialog, with scrollable content and
/// bounded height so it does not overflow on small screens.
Future<String?> _pickCustomerForSession(BuildContext context) async {
  final db = await AppDb().db;
  final rows = await db.query(
    'customers',
    orderBy: 'name COLLATE NOCASE',
  );

  if (rows.isEmpty) {
    // No customers configured yet – ask user to create first.
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('No customers'),
        content: const Text(
          'No customers found. Please create a customer first from the menu.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return null;
  }

  String? selectedId = rows.first['id'] as String?;
  final maxHeight = MediaQuery.of(context).size.height * 0.6;

  final result = await showDialog<String?>(
    context: context,
    builder: (dialogCtx) {
      return AlertDialog(
        title: const Text('Select Customer'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: maxHeight,
          ),
          child: SizedBox(
            width: double.maxFinite,
            child: StatefulBuilder(
              builder: (ctx, setState) {
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final c = rows[i];
                    final id = c['id'] as String;
                    final name = (c['name'] as String?) ?? '';
                    final phone = (c['phone'] as String?) ?? '';
                    final email = (c['email'] as String?) ?? '';
                    final subtitleParts = [
                      if (phone.isNotEmpty) phone,
                      if (email.isNotEmpty) email,
                    ];
                    final subtitle = subtitleParts.join(' · ');

                    return RadioListTile<String>(
                      value: id,
                      groupValue: selectedId,
                      onChanged: (v) => setState(() => selectedId = v),
                      title: Text(name),
                      subtitle: subtitle.isEmpty ? null : Text(subtitle),
                    );
                  },
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(selectedId),
            child: const Text('Start'),
          ),
        ],
      );
    },
  );

  return result;
}
