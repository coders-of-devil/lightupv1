import 'package:flutter/material.dart';

class BillPreviewSheet extends StatelessWidget {
  final Map<String, dynamic> session;
  final Map<String, dynamic> tableRow;

  final int minutes;
  final double ratePerHour;
  final double timeSubtotal;

  final List<Map<String, dynamic>> itemRows;
  final double itemsTotal;

  final double roundingTaxPercent; // settings.tax_percent
  final String roundingRule;       // settings.rounding_rule

  final double roundedSubtotal;    // rounded(timeSubtotal + itemsTotal)
  final double taxAmount;          // from roundedSubtotal * taxPercent / 100
  final double grandTotal;         // roundedSubtotal + taxAmount

  const BillPreviewSheet({
    super.key,
    required this.session,
    required this.tableRow,
    required this.minutes,
    required this.ratePerHour,
    required this.timeSubtotal,
    required this.itemRows,
    required this.itemsTotal,
    required this.roundingTaxPercent,
    required this.roundingRule,
    required this.roundedSubtotal,
    required this.taxAmount,
    required this.grandTotal,
  });

  @override
  Widget build(BuildContext context) {
    final tableName =
        (tableRow['name'] as String?)?.trim().isNotEmpty == true
            ? (tableRow['name'] as String)
            : 'Table ${tableRow['table_number']}';

    final sessionId = (session['id'] as String?) ?? '';
    final status = (session['status'] as String?) ?? 'running';

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              Text(
                'Bill Preview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Session: $sessionId',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 4),
              Text(
                'Table: $tableName  ·  Status: $status',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 12),

              Divider(color: Colors.grey.shade400),

              // Time row
              const SizedBox(height: 8),
              Text(
                'Time Charge',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _billRow(
                left:
                    '$minutes min  @  AED ${ratePerHour.toStringAsFixed(2)}/hr',
                right: 'AED ${timeSubtotal.toStringAsFixed(2)}',
              ),

              const SizedBox(height: 16),
              Text(
                'Items',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (itemRows.isEmpty)
                Text(
                  'No items added.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Colors.grey.shade600),
                )
              else
                Column(
                  children: [
                    for (final row in itemRows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _itemRow(row),
                      ),
                    const SizedBox(height: 4),
                    _billRow(
                      left: 'Items Total',
                      right: 'AED ${itemsTotal.toStringAsFixed(2)}',
                      isBold: true,
                    ),
                  ],
                ),

              const SizedBox(height: 16),
              Divider(color: Colors.grey.shade400),
              const SizedBox(height: 8),

              _billRow(
                left: 'Subtotal (Time + Items)',
                right: 'AED ${roundedSubtotal.toStringAsFixed(2)}',
                isBold: true,
              ),
              const SizedBox(height: 4),
              _billRow(
                left:
                    'Tax (${roundingTaxPercent.toStringAsFixed(2)}%)',
                right: 'AED ${taxAmount.toStringAsFixed(2)}',
              ),
              const SizedBox(height: 8),
              _billRow(
                left: 'Grand Total',
                right: 'AED ${grandTotal.toStringAsFixed(2)}',
                isBold: true,
                bigger: true,
              ),
              const SizedBox(height: 4),
              Text(
                'Rounding: $roundingRule',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey.shade600),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.print),
                      label: const Text('Print & Continue'),
                      onPressed: () async {
                        await _printBill(context);
                        // Return true so caller can continue ending session + payment
                        if (context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _billRow({
    required String left,
    required String right,
    bool isBold = false,
    bool bigger = false,
  }) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
      fontSize: bigger ? 16 : 14,
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            left,
            style: style,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          right,
          style: style,
          textAlign: TextAlign.right,
        ),
      ],
    );
  }

  Widget _itemRow(Map<String, dynamic> row) {
    // qty can be int or double from SQLite → treat as num safely
    final dynamic rawQty = row['qty'];
    final double qty = (rawQty is num) ? rawQty.toDouble() : 0.0;
    final String qtyStr =
        (qty % 1 == 0) ? qty.toInt().toString() : qty.toStringAsFixed(2);

    // Prices
    final double unitPrice =
        (row['unit_price_aed'] as num?)?.toDouble() ?? 0.0;

    // Try line_total_aed first, then total_aed, finally qty * unitPrice
    final double lineTotal =
        (row['line_total_aed'] as num?)?.toDouble() ??
        (row['total_aed'] as num?)?.toDouble() ??
        qty * unitPrice;

    final String name = (row['item_name'] as String?) ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Item name
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),

          // qty × unit price
          Text(
            '$qtyStr × ${unitPrice.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(width: 8),

          // line total (right aligned)
          SizedBox(
            width: 70,
            child: Text(
              lineTotal.toStringAsFixed(2),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }


  Future<void> _printBill(BuildContext context) async {
    // 🔥 TODO: Plug actual thermal printer logic here.
    //
    // For now this is just a placeholder to prove the flow.
    // Later we can integrate:
    //  - esc_pos_printer / esc_pos_utils (network printer)
    //  - blue_thermal_printer (Bluetooth)
    //  - or printing package for generic printers.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Printing to thermal printer (stub)…'),
      ),
    );
  }
}
