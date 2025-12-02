import 'package:bcrypt/bcrypt.dart';
import '../../core/db.dart';
import '../../core/time.dart';

class AuthService {
  final _db = AppDb();

  Future<bool> ensureAdminSeed({
    String email = 'admin@example.com',
    String password = 'admin123',
  }) async {
    final db = await _db.db;
    final res = await db.query('users', where: 'email=?', whereArgs: [email]);
    if (res.isNotEmpty) return true;
    final hash = BCrypt.hashpw(password, BCrypt.gensalt());
    final now = nowMs();
    await db.insert('users', {
      'id': 'u-admin-1',
      'full_name': 'Admin',
      'email': email,
      'password_hash': hash,
      'role': 'Admin',
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });
    return true;
  }

  Future<Map<String, dynamic>?> login(String email, String password) async {
    final db = await _db.db;
    final rows = await db.query('users', where: 'email=? AND status=?', whereArgs: [email, 'active']);
    if (rows.isEmpty) return null;
    final u = rows.first;
    final ok = BCrypt.checkpw(password, u['password_hash'] as String);
    return ok ? u : null;
  }
}
