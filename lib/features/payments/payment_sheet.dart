import 'package:flutter/material.dart';
import '../../data/repositories/payments_repo.dart';

class PaymentSheet extends StatefulWidget {
  final String sessionId;
  final double total;
  final String staffUserId;

  const PaymentSheet({
    super.key,
    required this.sessionId,
    required this.total,
    required this.staffUserId,
  });

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  final _repo = PaymentsRepo();

  String _method = 'cash'; // cash|card|upi|other
  final _refCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  bool _busy = false;
  double _alreadyPaid = 0;

  double get _remaining => (widget.total - _alreadyPaid).clamp(0, double.infinity);

  @override
  void initState() {
    super.initState();
    _prime();
  }

  Future<void> _prime() async {
    final paid = await _repo.getPaidSum(widget.sessionId);
    if (!mounted) return;
    setState(() {
      _alreadyPaid = paid;
      _amountCtrl.text = _remaining.toStringAsFixed(2);
    });
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _payNow() async {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }
    final remaining = _remaining;
    if (amount - remaining > 1e-6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Amount exceeds remaining AED ${remaining.toStringAsFixed(2)}')),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      // Add a payment row for the chosen method + amount
      await _repo.addPayment(
        sessionId: widget.sessionId,
        method: _method,
        amount: amount,
        reference: _refCtrl.text.isEmpty ? null : _refCtrl.text.trim(),
        staffUserId: widget.staffUserId,
      );

      // If fully settled, flip session to 'paid'
      await _repo.markSessionPaidIfSettled(widget.sessionId);

      // Recompute remaining after this payment
      final newPaid = await _repo.getPaidSum(widget.sessionId);
      if (!mounted) return;

      final still = (widget.total - newPaid).clamp(0, double.infinity);
      if (still <= 1e-6) {
        Navigator.of(context).pop(true); // fully paid, close with success
      } else {
        // Keep the sheet open and allow another payment (user can switch method)
        setState(() {
          _alreadyPaid = newPaid;
          _amountCtrl.text = still.toStringAsFixed(2);
          _busy = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Recorded AED ${amount.toStringAsFixed(2)} • Remaining AED ${still.toStringAsFixed(2)}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remaining;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16, right: 16, top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(height: 4, width: 56, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(99))),
            const SizedBox(height: 12),
            Text('Collect Payment', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('Due: AED ${widget.total.toStringAsFixed(2)}   •   Paid: AED ${_alreadyPaid.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Remaining: AED ${remaining.toStringAsFixed(2)}',
                style: TextStyle(fontWeight: FontWeight.w600, color: remaining <= 1e-6 ? Colors.green : null)),
            const SizedBox(height: 12),

            Row(
              children: [
                const Text('Method:'),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _method,
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'card', child: Text('Card')),
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _method = v ?? 'cash'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Use remaining',
                  onPressed: _busy ? null : () => setState(() => _amountCtrl.text = _remaining.toStringAsFixed(2)),
                  icon: const Icon(Icons.calculate),
                ),
              ],
            ),
            const SizedBox(height: 8),

            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (AED)',
                border: OutlineInputBorder(),
              ),
              enabled: !_busy,
            ),
            const SizedBox(height: 8),

            TextField(
              controller: _refCtrl,
              decoration: const InputDecoration(
                labelText: 'Reference (optional)',
                border: OutlineInputBorder(),
              ),
              enabled: !_busy,
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Close'),
                ),
                const Spacer(),
                FilledButton.icon(
                  icon: _busy
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check),
                  label: Text(_busy ? 'Processing...' : 'Add payment'),
                  onPressed: _busy ? null : _payNow,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
