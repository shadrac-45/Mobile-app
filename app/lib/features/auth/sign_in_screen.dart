import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/core/widgets/ember_brand_widgets.dart';
import 'package:nova_bank/core/widgets/ember_glass.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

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

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(authControllerProvider.notifier).refreshBiometricCapabilities(),
    );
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
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _showBioRetry = false;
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
      });
    }
  }

  Future<void> _editServerUrl() async {
    final storage = ref.read(tokenStorageProvider);
    final api = ref.read(apiClientProvider);
    final current = await api.getBaseUrl();
    if (!mounted) return;
    final ctrl = TextEditingController(text: current);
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
                hintText: 'http://127.0.0.1:8000',
                helperText: 'USB: 127.0.0.1:8000 · Emulator: 10.0.2.2:8000',
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server URL set to $saved')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? Colors.white : NovaColors.brandNavy;
    final subColor = isDark ? NovaColors.darkInk2 : NovaColors.lightInk2;
    final borderColor =
        isDark ? NovaColors.darkLine : const Color(0xFFC4D4EC);
    final fillColor = isDark ? const Color(0xFF131E42) : const Color(0xFFF3F7FD);

    final bioCaps = auth.biometricCapabilities;
    final bioIcon = (bioCaps?.hasFace == true && bioCaps?.hasFingerprint != true)
        ? Icons.face_rounded
        : Icons.fingerprint_rounded;
    final bioLabel = 'Sign in with ${bioCaps?.friendlyLabel ?? 'Biometrics'}';

    return EmberWaveAuthScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Server URL',
            icon: Icon(Icons.dns_outlined, color: headingColor),
            onPressed: _editServerUrl,
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            const EmberBrandHeader(markHeight: 72, wordmarkSize: 32),
            const SizedBox(height: 22),
            Text(
              'Welcome Back',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: headingColor,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sign in to continue',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: subColor),
            ),
            const SizedBox(height: 24),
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
                    color: NovaColors.brandElectric,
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
                    color: NovaColors.brandElectric,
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
                  color: NovaColors.failedBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: NovaColors.failedInk.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: NovaColors.failedInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_showBioRetry) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: NovaColors.failedInk,
                          minimumSize: const Size(44, 36),
                        ),
                        onPressed: _bioLoading ? null : _signInWithBiometrics,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Try biometric again'),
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
                color: isDark ? const Color(0xFF10204A) : NovaColors.brandTint,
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
                            ? NovaColors.brandInkDark.withValues(alpha: 0.35)
                            : NovaColors.brand.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark
                                ? NovaColors.brandElectric
                                : NovaColors.brand,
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
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: borderColor)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: subColor,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: borderColor)),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => context.push('/register'),
              child: const Text(
                'Create an Account',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: isDark
                  ? NovaColors.darkSurface.withValues(alpha: 0.90)
                  : Colors.white.withValues(alpha: 0.92),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: isDark
                          ? NovaColors.brandInkDark
                          : NovaColors.brand,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Demo account: 0245550101 · PIN 1234',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        _mobileCtrl.text = '0245550101';
                        _pinCtrl.text = '1234';
                      },
                      child: const Text('Fill'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
