import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_brand_widgets.dart';
import 'package:ember_bank/core/widgets/server_url_dialog.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _mobileCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _obscurePin = true;
  bool _loading = false;
  bool _bioLoading = false;
  String? _error;
  bool _showBioRetry = false;
  bool _showServerUrlAction = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      unawaited(ref.read(apiClientProvider).warmUp().catchError((Object _) => null));
      if (ref.read(authControllerProvider).biometricCapabilities == null) {
        ref.read(authControllerProvider.notifier).refreshBiometricCapabilities();
      }
    });
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final mobile = _mobileCtrl.text.trim();
    final pin = _pinCtrl.text.trim();
    if (mobile.length < 9 || pin.length != 4) {
      setState(() {
        _error = 'Enter your mobile number and 4-digit PIN.';
        _showBioRetry = false;
        _showServerUrlAction = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _showBioRetry = false;
      _showServerUrlAction = false;
    });
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .signIn(mobileNumber: mobile, pin: pin);
      if (!mounted) return;
      if (result.otpRequired && result.challengeId != null) {
        context.push(
          '/otp-verify',
          extra: OtpFlowArgs(
            purpose: 'DEVICE_BIND',
            challengeId: result.challengeId!,
            mobileNumber: mobile,
          ),
        );
      } else {
        context.go('/home');
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.detail;
          _showBioRetry = false;
          _showServerUrlAction = e.statusCode == 0;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signInWithBiometrics() async {
    setState(() {
      _bioLoading = true;
      _error = null;
      _showBioRetry = false;
      _showServerUrlAction = false;
    });
    final res = await ref
        .read(authControllerProvider.notifier)
        .signInWithBiometrics();
    if (!mounted) return;
    setState(() => _bioLoading = false);
    if (res.success) {
      context.go('/home');
    } else {
      setState(() {
        _error = res.errorMessage ?? 'Biometric authentication failed.';
        _showBioRetry = ref.read(authControllerProvider).canUseBiometricSignIn;
        _showServerUrlAction =
            (_error ?? '').toLowerCase().contains('unable to connect') ||
                (_error ?? '').toLowerCase().contains('timed out');
      });
    }
  }

  Future<void> _editServerUrl() => showServerUrlDialog(context, ref);

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? Colors.white : EmberColors.brandNavy;
    final subColor = isDark ? EmberColors.darkInk2 : EmberColors.lightInk2;
    final borderColor =
        isDark ? EmberColors.darkLine : const Color(0xFFC4D4EC);
    final fillColor = isDark ? const Color(0xFF131E42) : const Color(0xFFF3F7FD);

    final bioCaps = auth.biometricCapabilities;
    final bioIcon = (bioCaps?.hasFace == true && bioCaps?.hasFingerprint != true)
        ? Icons.face_rounded
        : Icons.fingerprint_rounded;
    final bioLabel = 'Sign in with ${bioCaps?.friendlyLabel ?? 'Biometrics'}';

    return EmberWaveAuthScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        toolbarHeight: 48,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(88, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                backgroundColor: isDark
                    ? EmberColors.darkSurface.withValues(alpha: 0.78)
                    : Colors.white.withValues(alpha: 0.86),
                side: BorderSide(color: borderColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: _editServerUrl,
              icon: Icon(Icons.dns_outlined, size: 15, color: headingColor),
              label: Text(
                'Server',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: headingColor,
                ),
              ),
            ),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 2, 24, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const EmberBrandHeader(markHeight: 58, wordmarkSize: 28),
            const SizedBox(height: 14),
            Text(
              'Welcome Back',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: headingColor,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Sign in to continue',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: subColor),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                hintText: 'Mobile number',
                prefixIcon: Icon(Icons.person_outline_rounded, color: headingColor),
                filled: true,
                fillColor: fillColor,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: borderColor, width: 1.2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(
                    color: EmberColors.brandElectric,
                    width: 1.8,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: _obscurePin,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: '4-digit PIN',
                counterText: '',
                prefixIcon: Icon(Icons.lock_outline_rounded, color: headingColor),
                suffixIcon: IconButton(
                  tooltip: _obscurePin ? 'Show PIN' : 'Hide PIN',
                  icon: Icon(
                    _obscurePin
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: headingColor,
                  ),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
                filled: true,
                fillColor: fillColor,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: borderColor, width: 1.2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(
                    color: EmberColors.brandElectric,
                    width: 1.8,
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.push('/pin-reset'),
                child: const Text(
                  'Forgot PIN?',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: EmberColors.failedBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: EmberColors.failedInk.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: EmberColors.failedInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_showBioRetry) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: EmberColors.failedInk,
                          minimumSize: const Size(44, 36),
                        ),
                        onPressed: _bioLoading ? null : _signInWithBiometrics,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Try biometric again'),
                      ),
                    ],
                    if (_showServerUrlAction) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const ValueKey('error-server-url-button'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: EmberColors.failedInk,
                          minimumSize: const Size(44, 36),
                        ),
                        onPressed: _editServerUrl,
                        icon: const Icon(Icons.dns_outlined, size: 18),
                        label: const Text('Configure Server URL'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 4),
            EmberGradientButton(
              onPressed: (_loading || _bioLoading) ? null : _submit,
              loading: _loading,
              child: const Text('Sign In'),
            ),
            if (auth.canUseBiometricSignIn) ...[
              const SizedBox(height: 14),
              Material(
                color: isDark ? const Color(0xFF10204A) : EmberColors.brandTint,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  key: const ValueKey('biometric-login-button'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: (_loading || _bioLoading) ? null : _signInWithBiometrics,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? EmberColors.brandInkDark.withValues(alpha: 0.35)
                            : EmberColors.brand.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark
                                ? EmberColors.brandElectric
                                : EmberColors.brand,
                            shape: BoxShape.circle,
                          ),
                          child: _bioLoading
                              ? const Padding(
                                  padding: EdgeInsets.all(11),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(bioIcon, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bioLabel,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: headingColor,
                                ),
                              ),
                              Text(
                                '${auth.biometricUserName ?? 'Saved account'} · ${auth.biometricMobileMasked ?? ''}',
                                style: TextStyle(fontSize: 12, color: subColor),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: headingColor),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Divider(color: borderColor)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: subColor,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: borderColor)),
              ],
            ),
            const SizedBox(height: 2),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => context.push('/register'),
              child: const Text(
                'Create an Account',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? EmberColors.darkSurface.withValues(alpha: 0.92)
                    : Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: isDark ? EmberColors.brandInkDark : EmberColors.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Demo: 0245550101 · PIN 1234',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: headingColor,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(52, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () {
                      _mobileCtrl.text = '0245550101';
                      _pinCtrl.text = '1234';
                    },
                    child: const Text(
                      'Fill',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
