import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/servives/auth_service.dart';
import '../auth/auth_providers.dart';
import 'package:go_router/go_router.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController(text: 'admin@example.com');
  final _pwd = TextEditingController(text: 'admin123');
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    // Ensure admin seed
    AuthService().ensureAdminSeed();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = !_busy && _email.text.isNotEmpty && _pwd.text.isNotEmpty;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Billiard Control', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 16),
                TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 12),
                TextField(controller: _pwd, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
                if (_err != null) ...[
                  const SizedBox(height: 8),
                  Text(_err!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: canSubmit ? _onLogin : null,
                  child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                               : const Text('Login'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onLogin() async {
    setState(() { _busy = true; _err = null; });
    final svc = AuthService();
    final user = await svc.login(_email.text.trim(), _pwd.text);
    if (user == null) {
      setState(() { _busy = false; _err = 'Invalid credentials'; });
      return;
    }
    ref.read(authStateProvider.notifier).state = user;
    if (mounted) context.go('/dashboard');
  }
}
