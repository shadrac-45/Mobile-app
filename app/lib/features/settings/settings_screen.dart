import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/core/widgets/server_url_dialog.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';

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

  Future<void> _editServerUrl() => showServerUrlDialog(context, ref);

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'EB';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  Future<void> _confirmSignOut({required bool allDevices}) async {
    final ok = await showEmberGlassDialog<bool>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              allDevices ? 'Sign out everywhere?' : 'Sign out of Ember Bank?',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              allDevices
                  ? 'This will revoke active sessions on all devices and clear biometric sign-in.'
                  : 'You can sign right back in with your PIN or biometrics.',
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Stay signed in'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: EmberColors.failedInk,
                    minimumSize: const Size(104, 44),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await ref
        .read(authControllerProvider.notifier)
        .signOut(allDevices: allDevices);
    if (mounted) context.go('/sign-in');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profile = auth.profile;
    final theme = profile?.preferences.theme ?? 'light';
    final textScale = auth.textScale == '1.1' || auth.textScale == '1.3'
        ? auth.textScale
        : '1';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fullName = profile?.fullName ?? 'Ember Bank Customer';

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
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          EmberColors.brandNavy,
                          EmberColors.brandElectric,
                        ],
                      ),
                    ),
                    child: Text(
                      _initials(fullName),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${profile?.mobileNumber ?? ''} · ${profile?.region ?? ''}',
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                _SegmentedSettingRow(
                  icon: Icons.brightness_6_outlined,
                  label: 'Theme',
                  value: theme,
                  options: const [
                    ('light', 'Light'),
                    ('dark', 'Dark'),
                    ('system', 'System'),
                  ],
                  onChanged: (v) => _updatePref({'theme': v}),
                ),
                const Divider(height: 1, indent: 52, endIndent: 16),
                _SegmentedSettingRow(
                  icon: Icons.text_fields_rounded,
                  label: 'Text size',
                  value: textScale,
                  options: const [
                    ('1', 'Default'),
                    ('1.1', 'Large'),
                    ('1.3', 'XL'),
                  ],
                  onChanged: (v) => _updatePref({'text_scale': v}),
                ),
                const Divider(height: 1, indent: 52, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.layers_clear_outlined),
                  title: const Text('Reduce transparency'),
                  value: auth.reduceTransparency,
                  onChanged: (v) => _updatePref({'reduce_transparency': v}),
                ),
                const Divider(height: 1, indent: 52, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.motion_photos_off_outlined),
                  title: const Text('Reduce motion'),
                  value: auth.reduceMotion,
                  onChanged: (v) => _updatePref({'reduce_motion': v}),
                ),
                const Divider(height: 1, indent: 52, endIndent: 16),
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
                        ? (isDark
                            ? EmberColors.brandInkDark
                            : EmberColors.brand)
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
                const Divider(height: 1, indent: 52, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.lock_reset_outlined),
                  title: const Text('Change PIN'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _changePin,
                ),
                const Divider(height: 1, indent: 52, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('Backend Server URL'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _editServerUrl,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  isDark ? EmberColors.failedInkDark : EmberColors.failedInk,
              side: BorderSide(
                color: (isDark
                        ? EmberColors.failedInkDark
                        : EmberColors.failedInk)
                    .withValues(alpha: 0.55),
              ),
            ),
            onPressed: () => _confirmSignOut(allDevices: false),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _confirmSignOut(allDevices: true),
            child: Text(
              'Sign out from all devices',
              style: TextStyle(
                color:
                    isDark ? EmberColors.failedInkDark : EmberColors.failedInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedSettingRow extends StatelessWidget {
  const _SegmentedSettingRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark ? EmberColors.brandElectric : EmberColors.brandNavy;
    final trackBg = isDark ? EmberColors.darkSurface2 : EmberColors.lightSurface2;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (optVal, optLabel) in options)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => onChanged(optVal),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 34),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: value == optVal ? activeBg : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        optLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: value == optVal
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: value == optVal
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
