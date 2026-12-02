import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';

import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/swipe/swipe_screen.dart';

class ClearlaneApp extends StatelessWidget {
  const ClearlaneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Clearlane',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const Gate(),
    );
  }
}

/// Decides between onboarding / permission screens and the swipe deck.
class Gate extends ConsumerStatefulWidget {
  const Gate({super.key});

  @override
  ConsumerState<Gate> createState() => _GateState();
}

class _GateState extends ConsumerState<Gate> with WidgetsBindingObserver {
  PermissionState? _perm;
  bool _checking = true;
  late bool _onboarded;

  @override
  void initState() {
    super.initState();
    _onboarded = ref.read(prefsProvider).getBool('onboarded') ?? false;
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from system settings or the permission dialog.
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final p = await ref.read(repositoryProvider).permissionState();
    if (!mounted) return;
    setState(() {
      _perm = p;
      _checking = false;
    });
  }

  Future<void> _request() async {
    final p = await ref.read(repositoryProvider).requestPermission();
    await ref.read(prefsProvider).setBool('onboarded', true);
    if (!mounted) return;
    setState(() {
      _perm = p;
      _onboarded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final repo = ref.read(repositoryProvider);
    final hasAccess =
        _perm == PermissionState.authorized || _perm == PermissionState.limited;
    if (!hasAccess || !_onboarded) {
      return OnboardingScreen(
        permission: _perm,
        onRequest: _request,
        onOpenSettings: repo.openSettings,
      );
    }
    return SwipeScreen(
      limited: _perm == PermissionState.limited,
      onManageLimited: repo.manageLimitedAccess,
      onOpenSettings: repo.openSettings,
    );
  }
}
