import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/servives/auth_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await AuthService().ensureAdminSeed(); // ensures admin exists
    if (!mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FlutterLogo(size: 96),
          SizedBox(height: 16),
          CircularProgressIndicator(),
          SizedBox(height: 8),
          Text('Starting…'),
        ],
      )),
    );
  }
}
