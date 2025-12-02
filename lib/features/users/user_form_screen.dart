import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../core/db.dart';
import '../../core/time.dart';
import 'package:bcrypt/bcrypt.dart';
import 'package:go_router/go_router.dart';

class UserFormScreen extends StatefulWidget {
  final String? id;
  const UserFormScreen({super.key, this.id});

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _db = AppDb();
  final _uuid = const Uuid();

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'Staff';
  bool _loading = false;
  bool _initializing = true;

  @override
  void initState() {
    super.initState();
    _loadIfEditing();
  }

  Future<void> _loadIfEditing() async {
    if (widget.id == null) {
      setState(() => _initializing = false);
      return;
    }
    final db = await _db.db;
    final rows = await db.query('users', where: 'id=?', whereArgs: [widget.id]);
    if (rows.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User not found')));
        context.pop(false);
      }
      return;
    }
    final u = rows.first;
    _name.text = (u['full_name'] as String?) ?? '';
    _email.text = (u['email'] as String?) ?? '';
    _role = (u['role'] as String?) ?? 'Staff';
    setState(() => _initializing = false);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.id != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit User' : 'New User')),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    TextField(controller: _name, decoration: const InputDecoration(labelText:'Full name')),
                    const SizedBox(height:8),
                    TextField(controller: _email, decoration: const InputDecoration(labelText:'Email')),
                    const SizedBox(height:8),
                    if (!editing)
                      TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText:'Password')),
                    const SizedBox(height:8),
                    DropdownButtonFormField<String>(
                      value: _role,
                      items: const ['Admin','Manager','Staff'].map((e)=>DropdownMenuItem(value:e, child: Text(e))).toList(),
                      onChanged: (v)=> setState(()=> _role=v??'Staff'),
                      decoration: const InputDecoration(labelText:'Role'),
                    ),
                    const SizedBox(height:16),
                    Row(children: [
                      OutlinedButton(onPressed: _loading?null:() => context.pop(false), child: const Text('Cancel')),
                      const Spacer(),
                      FilledButton(onPressed: _loading?null:_save,
                        child: _loading
                          ? const SizedBox(height:18,width:18,child:CircularProgressIndicator(strokeWidth:2))
                          : const Text('Save')),
                    ])
                  ]),
                ),
              ),
            ),
    );
  }

  Future<void> _save() async {
    if (_name.text.isEmpty || _email.text.isEmpty || (widget.id==null && _password.text.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill required fields')));
      return;
    }
    setState(()=> _loading=true);
    try {
      final db = await _db.db;
      final now = nowMs();
      if (widget.id == null) {
        await db.insert('users', {
          'id': _uuid.v4(),
          'full_name': _name.text,
          'email': _email.text,
          'password_hash': BCrypt.hashpw(_password.text, BCrypt.gensalt()),
          'role': _role,
          'status': 'active',
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update('users', {
          'full_name': _name.text,
          'email': _email.text,
          'role': _role,
          'updated_at': now,
        }, where: 'id=?', whereArgs: [widget.id]);
      }
      if (!mounted) return;
      context.pop(true); // tell caller to refresh
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(()=> _loading=false);
    }
  }
}
