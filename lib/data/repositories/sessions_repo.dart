import '../../core/db.dart';
import '../../core/time.dart';
import 'package:uuid/uuid.dart';

class SessionsRepo {
  final _db = AppDb();
  final _uuid = const Uuid();

  Future<Map<String, dynamic>?> getActiveForTable(String tableId) async {
    final db = await _db.db;
    final rows = await db.query('sessions',
        where: 'table_id=? AND status IN ("running","overdue")', whereArgs: [tableId], orderBy: 'started_at DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<String> start({
    required String tableId,
    required String staffUserId,
    double? rateAedPerHr,
    String? customerId,        // 👈 NEW
    String? notes,
  }) async {
    final db = await _db.db;
    final id = _uuid.v4();
    final now = nowMs();

    await db.insert('sessions', {
      'id': id,
      'table_id': tableId,
      'staff_user_id': staffUserId,
      'status': 'running',
      'started_at': now,
      'rate_aed_per_hr': rateAedPerHr ?? 0,
      'subtotal_aed': null,
      'total_aed': null,
      'customer_id': customerId,   // 👈 NEW
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });

    return id;
  }


  Future<void> end({
    required String sessionId,
    required double subtotal,
    required double total,
  }) async {
    final db = await _db.db;
    final now = nowMs();
    await db.update('sessions', {
      'status': 'ended',
      'ended_at': now,
      'subtotal_aed': subtotal,
      'total_aed': total,
      'updated_at': now,
    }, where: 'id=?', whereArgs: [sessionId]);
  }

  Future<void> markPaid({
    required String sessionId,
  }) async {
    final db = await _db.db;
    await db.update('sessions', {'status': 'paid', 'updated_at': nowMs()}, where: 'id=?', whereArgs: [sessionId]);
  }
}
