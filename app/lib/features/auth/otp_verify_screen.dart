import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/config/app_config.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

class OtpVerifyScreen extends ConsumerStatefulWidget {
  const OtpVerifyScreen({super.key, required this.args});

  final OtpFlowArgs args;

  @override
  ConsumerState<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends ConsumerState<OtpVerifyScreen> {
  final _otpCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDevOtp() async {
    try {
      final code = await ref
          .read(authControllerProvider.notifier)
          .fetchLatestDevOtp(
            challengeId: widget.args.challengeId,
            mobile: widget.args.mobileNumber,
          );
      if (!mounted) return;
      if (code != null) {
        _otpCtrl.text = code;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dev OTP loaded: $code')),
        );
      } else {
        setState(() => _error = 'No dev OTP found for this challenge.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
  }

  Future<void> _verify() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit verification code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      if (widget.args.purpose == 'REGISTER') {
        await auth.verifyRegistrationOtp(
          challengeId: widget.args.challengeId,
          otpCode: code,
        );
        if (mounted) context.go('/home');
      } else if (widget.args.purpose == 'DEVICE_BIND') {
        await auth.verifyDeviceBindOtp(
          challengeId: widget.args.challengeId,
          otpCode: code,
        );
        if (mounted) context.go('/home');
      } else {
        final resetToken = await auth.verifyPinResetOtp(
          challengeId: widget.args.challengeId,
          otpCode: code,
        );
        if (mounted) context.push('/pin-reset/confirm', extra: resetToken);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.args.purpose) {
      'REGISTER' => 'Verify Your Number',
      'DEVICE_BIND' => 'Verify New Device',
      _ => 'Verify Reset Code',
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Enter the 6-digit code sent to ${widget.args.mobileNumber}.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 8,
                ),
                decoration: const InputDecoration(
                  hintText: '000000',
                  counterText: '',
                ),
              ),
              if (AppConfig.devToolsEnabled) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _fetchDevOtp,
                    icon: const Icon(Icons.bug_report_outlined, size: 18),
                    label: const Text('Fetch Dev OTP'),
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
                onPressed: _loading ? null : _verify,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Verify Code'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
