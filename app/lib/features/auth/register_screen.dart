import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

const _ghanaRegions = [
  'Greater Accra',
  'Ashanti',
  'Central',
  'Eastern',
  'Western',
  'Volta',
  'Northern',
  'Upper East',
  'Upper West',
  'Bono',
];

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String _region = _ghanaRegions.first;
  bool _consent = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_consent) {
      setState(() => _error = 'Please accept the privacy notice to continue.');
      return;
    }
    if (_nameCtrl.text.trim().length < 2 || _pinCtrl.text.trim().length != 4) {
      setState(() => _error = 'Enter your name, mobile number, and 4-digit PIN.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final challengeId = await ref
          .read(authControllerProvider.notifier)
          .register(
            fullName: _nameCtrl.text.trim(),
            mobileNumber: _mobileCtrl.text.trim(),
            region: _region,
            pin: _pinCtrl.text.trim(),
            consentAccepted: _consent,
          );
      if (!mounted) return;
      context.push(
        '/otp-verify',
        extra: OtpFlowArgs(
          purpose: 'REGISTER',
          challengeId: challengeId,
          mobileNumber: _mobileCtrl.text.trim(),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Open a demo Everyday Account with GH₵ 1,000.00 welcome balance after OTP verification.',
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  hintText: '0241234567',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _region,
                items: _ghanaRegions
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _region = v);
                },
                decoration: const InputDecoration(
                  labelText: 'Region',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'Choose 4-digit PIN',
                  helperText: 'Avoid obvious PINs like 1234 or 0000.',
                  prefixIcon: Icon(Icons.lock_outline),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I consent to Ember Bank processing this demo profile data.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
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
              const SizedBox(height: 18),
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
                    : const Text('Continue to OTP Verification'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
