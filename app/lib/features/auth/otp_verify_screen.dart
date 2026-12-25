import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_brand_widgets.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';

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
  String? _loadedDemoOtp;

  @override
  void initState() {
    super.initState();
    if (AppConfig.devToolsEnabled) {
      Future.microtask(() => _fetchDevOtp(silentIfUnavailable: true));
    }
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDevOtp({bool silentIfUnavailable = false}) async {
    try {
      final code = await ref
          .read(authControllerProvider.notifier)
          .fetchLatestDevOtp(
            challengeId: widget.args.challengeId,
            mobile: widget.args.mobileNumber,
          );
      if (!mounted) return;
      if (code != null && code.isNotEmpty) {
        setState(() {
          _loadedDemoOtp = code;
          if (_otpCtrl.text.trim().isEmpty) {
            _otpCtrl.text = code;
          }
          _error = null;
        });
        if (!silentIfUnavailable) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Simulated demo OTP loaded: $code')),
          );
        }
      } else if (!silentIfUnavailable) {
        setState(() => _error = 'No simulated OTP found for this challenge.');
      }
    } on ApiException catch (e) {
      if (mounted && !silentIfUnavailable) {
        setState(() => _error = e.detail);
      }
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
    return EmberWaveAuthScaffold(
      appBar: AppBar(title: Text(title)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const EmberBrandHeader(markHeight: 52, wordmarkSize: 22),
            const SizedBox(height: 20),
            Text(
              'Enter the 6-digit verification code for ${widget.args.mobileNumber}.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (_loadedDemoOtp != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: EmberColors.brandTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: EmberColors.brandInk.withValues(alpha: 0.20),
                  ),
                ),
                child: Text(
                  'Simulated Demo OTP: $_loadedDemoOtp (no real SMS is sent in demo mode)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: EmberColors.brandInk,
                  ),
                ),
              ),
            ],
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
                  color: EmberColors.failedBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: EmberColors.failedInk),
                ),
              ),
            ],
            const SizedBox(height: 20),
            EmberGradientButton(
              onPressed: _loading ? null : _verify,
              loading: _loading,
              child: const Text('Verify Code'),
            ),
          ],
        ),
      ),
    );
  }
}
