import 'package:flutter/material.dart';
import '../../data/repositories/payments_repo.dart';

class PaymentSheetSplit extends StatefulWidget {
  final String sessionId;
  final double total;        // session total
  final double alreadyPaid;  // sum of existing payments
  final String staffUserId;  // current user

  const PaymentSheetSplit({
    super.key,
    required this.sessionId,
    required this.total,
    required this.alreadyPaid,
    required this.staffUserId,
  });

  @override
  State<PaymentSheetSplit> createState() => _PaymentSheetSplitState();
}

class _PaymentSheetSplitState extends State<PaymentSheetSplit> {
  final _repo = PaymentsRepo();

  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  String _method = 'cash';
  bool _busy = false;

  double get _remaining => (widget.total - widget.alreadyPaid).clamp(0, double.infinity);

  @override
  void initState() {
    super.initState();
    _amountCtrl.text = _remaining.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _addOne() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }
    final remaining = _remaining;
    if (amt - remaining > 1e-6) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Amount exceeds remaining AED ${remaining.toStringAsFixed(2)}')));
      return;
    }

    setState(()=>_busy=true);
    await _repo.addPayment(
      sessionId: widget.sessionId,
      method: _method,
      amount: amt,
      reference: _refCtrl.text.isEmpty ? null : _refCtrl.text.trim(),
      staffUserId: widget.staffUserId,
    );
    final newPaid = await _repo.getPaidSum(widget.sessionId);
    await _repo.markSessionPaidIfSettled(widget.sessionId);
    setState(()=>_busy=false);

    final still = (widget.total - newPaid).clamp(0, double.infinity);
    if (still <= 1e-6) {
      if (mounted) Navigator.of(context).pop(true); // fully settled
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Recorded AED ${amt.toStringAsFixed(2)} • Remaining AED ${still.toStringAsFixed(2)}')),
      );
      setState(() {
        _amountCtrl.text = still.toStringAsFixed(2);
      });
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
            Text('Settle Payment', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('Remaining: AED ${remaining.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  onChanged: (v) => setState(() => _method = v ?? 'cash'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Use remaining',
                  onPressed: () => setState(() => _amountCtrl.text = remaining.toStringAsFixed(2)),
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
            ),
            const SizedBox(height: 8),

            TextField(
              controller: _refCtrl,
              decoration: const InputDecoration(
                labelText: 'Reference (optional)',
                border: OutlineInputBorder(),
              ),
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
                  icon: _busy ? const SizedBox(height:18,width:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.add),
                  label: Text(_busy ? 'Saving...' : 'Add payment'),
                  onPressed: _busy ? null : _addOne,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
