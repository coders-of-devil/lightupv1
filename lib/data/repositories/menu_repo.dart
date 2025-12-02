import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';

class MenuRepo {
  final _db = AppDb();
  final _uuid = const Uuid();

  // -------- CATEGORIES --------
  Future<List<Map<String, dynamic>>> getCategories() async {
    final db = await _db.db;
    return db.query('menu_categories', orderBy: 'sort_order ASC, name COLLATE NOCASE');
  }

  Future<String> createCategory(String name, {int sortOrder = 0}) async {
    final db = await _db.db;
    final id = _uuid.v4();
    final now = nowMs();
    await db.insert('menu_categories', {
      'id': id,
      'name': name,
      'sort_order': sortOrder,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> updateCategory(String id, String name, {int sortOrder = 0}) async {
    final db = await _db.db;
    await db.update(
      'menu_categories',
      {
        'name': name,
        'sort_order': sortOrder,
        'updated_at': nowMs(),
      },
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> deleteCategory(String id) async {
    final db = await _db.db;
    await db.delete('menu_categories', where: 'id=?', whereArgs: [id]);
  }

  // -------- ITEMS --------
  Future<List<Map<String, dynamic>>> getItems({String? search, String? categoryId}) async {
    final db = await _db.db;

    final where = <String>[];
    final args = <Object?>[];

    if (search != null && search.trim().isNotEmpty) {
      where.add('(mi.name LIKE ? OR mi.sku LIKE ?)');
      final q = '%${search.trim()}%';
      args.addAll([q, q]);
    }

    if (categoryId != null) {
      where.add('mi.category_id = ?');
      args.add(categoryId);
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';

    final rows = await db.rawQuery('''
      SELECT mi.*, mc.name AS category_name
      FROM menu_items mi
      LEFT JOIN menu_categories mc ON mc.id = mi.category_id
      $whereClause
      ORDER BY mc.sort_order ASC, mi.name COLLATE NOCASE
    ''', args);

    return rows;
  }

  Future<String> createItem({
    required String name,
    required double priceAed,
    String? categoryId,
    String? sku,
    String type = 'other', // 'game','food','drink','other'
  }) async {
    final db = await _db.db;
    final id = _uuid.v4();
    final now = nowMs();
    await db.insert('menu_items', {
      'id': id,
      'name': name,
      'category_id': categoryId,
      'sku': sku,
      'type': type,
      'price_aed': priceAed,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> updateItem({
    required String id,
    required String name,
    required double priceAed,
    String? categoryId,
    String? sku,
    String type = 'other',
    bool isActive = true,
  }) async {
    final db = await _db.db;
    await db.update(
      'menu_items',
      {
        'name': name,
        'category_id': categoryId,
        'sku': sku,
        'type': type,
        'price_aed': priceAed,
        'is_active': isActive ? 1 : 0,
        'updated_at': nowMs(),
      },
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> deleteItem(String id) async {
    final db = await _db.db;
    await db.delete('menu_items', where: 'id=?', whereArgs: [id]);
  }
}
