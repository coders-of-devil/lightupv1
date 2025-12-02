import '../../core/db.dart';
import 'package:sqflite/sqflite.dart';

class TablesRepo {
  final _db = AppDb();

  Future<List<Map<String, dynamic>>> listActive() async {
    final db = await _db.db;
    return db.query('tables', where: 'status=?', whereArgs: ['active'], orderBy: 'table_number ASC');
  }

  Future<void> upsert({
    required String id,
    required int tableNumber,
    required int relayChannel,
    required double baseRateAed,
    String? name,
    String status = 'active',
    String? notes,
    required int now,
  }) async {
    final db = await _db.db;
    await db.insert('tables', {
      'id': id,
      'table_number': tableNumber,
      'name': name,
      'status': status,
      'relay_channel': relayChannel,
      'base_rate_aed': baseRateAed,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    await db.update('tables', {
      'name': name,
      'status': status,
      'relay_channel': relayChannel,
      'base_rate_aed': baseRateAed,
      'notes': notes,
      'updated_at': now,
    }, where: 'id=?', whereArgs: [id]);
  }
}
