import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';

class PaymentsRepo {
  final _db = AppDb();
  final _uuid = const Uuid();

  Future<Map<String, dynamic>?> getSession(String sessionId) async {
    final db = await _db.db;
    final rows = await db.query('sessions', where: 'id=?', whereArgs: [sessionId], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<double> getSessionTotal(String sessionId) async {
    final s = await getSession(sessionId);
    return (s?['total_aed'] as num?)?.toDouble() ?? 0.0;
  }

  Future<double> getPaidSum(String sessionId) async {
    final db = await _db.db;
    final rows = await db.rawQuery(
      "SELECT IFNULL(SUM(amount_aed),0) AS paid FROM payments WHERE session_id=? AND status='paid'",
      [sessionId],
    );
    return (rows.first['paid'] as num).toDouble();
  }

  Future<String> addPayment({
    required String sessionId,
    required String method, // cash|card|upi|other
    required double amount,
    String? reference,
    required String staffUserId,
    String status = 'paid',
  }) async {
    final db = await _db.db;
    final id = _uuid.v4();
    final now = nowMs();
    await db.insert('payments', {
      'id': id,
      'session_id': sessionId,
      'method': method,
      'status': status,
      'amount_aed': amount,
      'paid_at': now,
      'reference': reference,
      'staff_user_id': staffUserId,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> markSessionPaidIfSettled(String sessionId) async {
    final db = await _db.db;
    final total = await getSessionTotal(sessionId);
    final paid = await getPaidSum(sessionId);
    if (paid + 1e-6 >= total && total > 0) {
      await db.update(
        'sessions',
        {
          'status': 'paid',
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id=?',
        whereArgs: [sessionId],
      );
    }
  }
}
