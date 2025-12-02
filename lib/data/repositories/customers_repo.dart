import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';

class CustomersRepo {
  final _db = AppDb();
  final _uuid = const Uuid();

  Future<List<Map<String, dynamic>>> getAll({String? search}) async {
    final db = await _db.db;
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${search.trim()}%';
      return db.query(
        'customers',
        where: 'name LIKE ? OR phone LIKE ? OR email LIKE ?',
        whereArgs: [q, q, q],
        orderBy: 'name COLLATE NOCASE',
      );
    }
    return db.query('customers', orderBy: 'name COLLATE NOCASE');
  }

  Future<Map<String, dynamic>?> getById(String id) async {
    final db = await _db.db;
    final rows = await db.query('customers', where: 'id=?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<String> create({
    required String name,
    String? phone,
    String? email,
    String? notes,
  }) async {
    final db = await _db.db;
    final id = _uuid.v4();
    final now = nowMs();
    await db.insert('customers', {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> update({
    required String id,
    required String name,
    String? phone,
    String? email,
    String? notes,
  }) async {
    final db = await _db.db;
    final now = nowMs();
    await db.update(
      'customers',
      {
        'name': name,
        'phone': phone,
        'email': email,
        'notes': notes,
        'updated_at': now,
      },
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> delete(String id) async {
    final db = await _db.db;
    await db.delete('customers', where: 'id=?', whereArgs: [id]);
  }
}
