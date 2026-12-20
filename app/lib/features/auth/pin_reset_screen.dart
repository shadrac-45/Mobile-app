import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/config/app_config.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

class PinResetRequestScreen extends ConsumerStatefulWidget {
  const PinResetRequestScreen({super.key});

  @override
  ConsumerState<PinResetRequestScreen> createState() =>
      _PinResetRequestScreenState();
}

class _PinResetRequestScreenState extends ConsumerState<PinResetRequestScreen> {
  final _mobileCtrl = TextEditingController();
  bool _loading = false;
  String? _message;
  String? _error;

  @override
  void dispose() {
    _mobileCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final mobile = _mobileCtrl.text.trim();
    if (mobile.length < 9) {
      setState(() => _error = 'Enter a valid Ghana mobile number.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      await auth.requestPinReset(mobile);
      if (AppConfig.devToolsEnabled) {
        final devItem = await auth.fetchLatestDevResetChallenge(mobile);
        if (devItem != null && mounted) {
          context.push(
            '/otp-verify',
            extra: OtpFlowArgs(
              purpose: 'PIN_RESET',
              challengeId: devItem['challenge_id'].toString(),
              mobileNumber: mobile,
            ),
          );
          return;
        }
      }
      if (mounted) {
        setState(
          () => _message =
              'If that mobile number is registered, a verification code has been sent.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset PIN')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Enter your registered mobile number to request a PIN reset code.',
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NovaColors.successBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _message!,
                    style: const TextStyle(color: NovaColors.successInk),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NovaColors.failedBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: NovaColors.failedInk),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Send Reset Code'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PinResetConfirmScreen extends ConsumerStatefulWidget {
  const PinResetConfirmScreen({super.key, required this.resetToken});

  final String resetToken;

  @override
  ConsumerState<PinResetConfirmScreen> createState() =>
      _PinResetConfirmScreenState();
}

class _PinResetConfirmScreenState extends ConsumerState<PinResetConfirmScreen> {
  final _pinCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pinCtrl.text.trim().length != 4) {
      setState(() => _error = 'Enter a strong 4-digit PIN.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).confirmPinReset(
            resetToken: widget.resetToken,
            newPin: _pinCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PIN updated. Please sign in.')),
      );
      context.go('/sign-in');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set New PIN')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'New 4-digit PIN',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: NovaColors.failedInk)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: const Text('Save New PIN'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
