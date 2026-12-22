import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/auth/biometric_service.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/glass_tokens.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/core/widgets/ember_glass.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(authControllerProvider.notifier).refreshBiometricCapabilities(),
    );
  }

  Future<void> _toggleBiometrics(bool enable) async {
    final notifier = ref.read(authControllerProvider.notifier);
    if (enable) {
      final outcome = await notifier.enableBiometricLogin();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            outcome == BiometricAuthOutcome.authenticated
                ? 'Biometric login enabled.'
                : outcome.userMessage,
          ),
        ),
      );
    } else {
      await notifier.disableBiometricLogin();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Biometric login disabled.')),
      );
    }
  }

  Future<void> _updatePref(Map<String, dynamic> updates) async {
    try {
      await ref.read(authControllerProvider.notifier).updateSettings(updates);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    }
  }

  Future<void> _changePin() async {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final ok = await showEmberGlassDialog<bool>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Change PIN',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: curCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Current PIN',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: newCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'New strong PIN',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(92, 44)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Update'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).post(
        '/v1/auth/pin/change',
        data: {
          'current_pin': curCtrl.text.trim(),
          'new_pin': newCtrl.text.trim(),
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PIN updated successfully.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    }
  }

  Future<void> _editServerUrl() async {
    final api = ref.read(apiClientProvider);
    final storage = ref.read(tokenStorageProvider);
    final ctrl = TextEditingController(text: await api.getBaseUrl());
    if (!mounted) return;
    final saved = await showEmberGlassDialog<String>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backend Server URL',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                helperText: 'USB: http://127.0.0.1:8000',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(84, 44)),
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (saved != null) {
      await storage.saveCustomApiBaseUrl(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profile = auth.profile;
    final theme = profile?.preferences.theme ?? 'light';
    final textScale = auth.textScale == '1.1' || auth.textScale == '1.3'
        ? auth.textScale
        : '1';

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          EmberGlassTokens.dockBottomClearance +
              MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: NovaColors.brandTint,
                child: Icon(Icons.person_outline, color: NovaColors.brand),
              ),
              title: Text(
                profile?.fullName ?? 'Ember Bank Customer',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${profile?.mobileNumber ?? ''} · ${profile?.region ?? ''}',
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Display & Accessibility',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('Theme'),
                  trailing: DropdownButton<String>(
                    value: theme,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'light', child: Text('Light')),
                      DropdownMenuItem(value: 'dark', child: Text('Dark')),
                      DropdownMenuItem(value: 'system', child: Text('System')),
                    ],
                    onChanged: (v) {
                      if (v != null) _updatePref({'theme': v});
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.text_fields_rounded),
                  title: const Text('Text size'),
                  trailing: DropdownButton<String>(
                    value: textScale,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: '1', child: Text('Default')),
                      DropdownMenuItem(value: '1.1', child: Text('Large')),
                      DropdownMenuItem(
                        value: '1.3',
                        child: Text('Extra large'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) _updatePref({'text_scale': v});
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.layers_clear_outlined),
                  title: const Text('Reduce transparency'),
                  value: auth.reduceTransparency,
                  onChanged: (v) => _updatePref({'reduce_transparency': v}),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.motion_photos_off_outlined),
                  title: const Text('Reduce motion'),
                  value: auth.reduceMotion,
                  onChanged: (v) => _updatePref({'reduce_motion': v}),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_outlined),
                  title: const Text('Hide balance when I sign in'),
                  value: auth.hideBalanceOnSignin,
                  onChanged: (v) => _updatePref({'hide_balance_on_signin': v}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Security',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  key: const ValueKey('settings-biometric-switch'),
                  secondary: Icon(
                    auth.biometricCapabilities?.hasFace == true &&
                            auth.biometricCapabilities?.hasFingerprint != true
                        ? Icons.face_rounded
                        : Icons.fingerprint_rounded,
                    color: auth.biometricAvailable
                        ? (Theme.of(context).brightness == Brightness.dark
                            ? NovaColors.brandInkDark
                            : NovaColors.brand)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  title: const Text('Biometric Login'),
                  subtitle: Text(
                    auth.biometricAvailable
                        ? '${auth.biometricEnabled ? 'Enabled' : 'Disabled'} · ${auth.biometricCapabilities!.statusDescription}'
                        : (auth.biometricCapabilities?.statusDescription ??
                            'Unavailable on this device — use your mobile number and PIN.'),
                  ),
                  value: auth.biometricEnabled && auth.biometricAvailable,
                  onChanged: auth.biometricAvailable ? _toggleBiometrics : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_reset_outlined),
                  title: const Text('Change PIN'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _changePin,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('Backend Server URL'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _editServerUrl,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
              if (context.mounted) context.go('/sign-in');
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () async {
              await ref
                  .read(authControllerProvider.notifier)
                  .signOut(allDevices: true);
              if (context.mounted) context.go('/sign-in');
            },
            child: const Text(
              'Sign out from all devices',
              style: TextStyle(color: NovaColors.failedInk),
            ),
          ),
        ],
      ),
    );
  }
}
