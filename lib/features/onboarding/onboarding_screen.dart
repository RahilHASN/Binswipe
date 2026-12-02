import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    super.key,
    required this.permission,
    required this.onRequest,
    required this.onOpenSettings,
  });

  final PermissionState? permission;
  final Future<void> Function() onRequest;
  final Future<void> Function() onOpenSettings;

  bool get _denied =>
      permission == PermissionState.denied || permission == PermissionState.restricted;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Icon(Icons.swipe, size: 56, color: t.colorScheme.primary),
              const SizedBox(height: 16),
              Text('Clearlane', style: t.textTheme.displaySmall),
              const SizedBox(height: 8),
              Text('Clean up your gallery one swipe at a time.',
                  style: t.textTheme.titleMedium),
              const SizedBox(height: 28),
              const _Point(
                icon: Icons.photo_library_outlined,
                title: 'Why we need access',
                body: 'Clearlane has to read your photos and videos to show them to you, '
                    'and to move the ones you pick to trash when you confirm.',
              ),
              const _Point(
                icon: Icons.lock_outline,
                title: 'Private by design',
                body: 'Everything happens on your phone. No internet permission, '
                    'no analytics, no ads, no uploads.',
              ),
              const _Point(
                icon: Icons.verified_user_outlined,
                title: 'Nothing is deleted without your OK',
                body: 'Swiping left only marks a photo. Files stay untouched until you '
                    'review and confirm.',
              ),
              if (_denied) ...[
                const SizedBox(height: 12),
                Text(
                  'Access is turned off. Enable Photos and videos for Clearlane in '
                  'system settings, then come back.',
                  style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.error),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _denied ? onOpenSettings : onRequest,
                  child: Text(_denied ? 'Open settings' : 'Grant access'),
                ),
              ),
              if (_denied)
                SizedBox(
                  width: double.infinity,
                  child: TextButton(onPressed: onRequest, child: const Text('Try again')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: t.colorScheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: t.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
