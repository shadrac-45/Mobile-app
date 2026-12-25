import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_brand_widgets.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/onboarding/onboarding_models.dart';

/// 10-stage guided customer onboarding flow (Stage 0 Welcome, Stages 1–8
/// registration steps with progress bar & Edit shortcuts, Stage 9 Success).
class OnboardingFlowScreen extends ConsumerStatefulWidget {
  const OnboardingFlowScreen({super.key, this.initialStep = 0});

  final int initialStep;

  @override
  ConsumerState<OnboardingFlowScreen> createState() =>
      _OnboardingFlowScreenState();
}

class _OnboardingFlowScreenState extends ConsumerState<OnboardingFlowScreen> {
  final _draft = OnboardingDraft();
  late int _step;
  bool _returningToReview = false;
  bool _submitting = false;
  String? _stepError;

  // Controllers kept alive across step edits so user never loses typed input.
  final _firstNameCtrl = TextEditingController();
  final _middleNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _postalCtrl = TextEditingController();

  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _altPhoneCtrl = TextEditingController();
  final _emailOtpCtrl = TextEditingController();
  final _phoneOtpCtrl = TextEditingController();

  final _idNumberCtrl = TextEditingController();
  final _occupationCtrl = TextEditingController();
  final _employerCtrl = TextEditingController();

  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  final _customQ1Ctrl = TextEditingController();
  final _answer1Ctrl = TextEditingController();
  final _customQ2Ctrl = TextEditingController();
  final _answer2Ctrl = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureA1 = true;
  bool _obscureA2 = true;

  static const int _totalFormSteps = 8;

  static const List<String> _stepTitles = [
    'Welcome',
    'Personal Information',
    'Contact & Verification',
    'Identity Verification',
    'Employment & Profile',
    'Security Setup',
    'Account Preferences',
    'Terms & Consent',
    'Final Review',
    'Account Created',
  ];

  @override
  void initState() {
    super.initState();
    _step = widget.initialStep.clamp(0, 9);
  }

  @override
  void dispose() {
    for (final c in [
      _firstNameCtrl,
      _middleNameCtrl,
      _lastNameCtrl,
      _addressCtrl,
      _cityCtrl,
      _postalCtrl,
      _mobileCtrl,
      _emailCtrl,
      _altPhoneCtrl,
      _emailOtpCtrl,
      _phoneOtpCtrl,
      _idNumberCtrl,
      _occupationCtrl,
      _employerCtrl,
      _passwordCtrl,
      _confirmPasswordCtrl,
      _pinCtrl,
      _confirmPinCtrl,
      _customQ1Ctrl,
      _answer1Ctrl,
      _customQ2Ctrl,
      _answer2Ctrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncDraftFromControllers() {
    _draft
      ..firstName = _firstNameCtrl.text.trim()
      ..middleName = _middleNameCtrl.text.trim()
      ..lastName = _lastNameCtrl.text.trim()
      ..residentialAddress = _addressCtrl.text.trim()
      ..city = _cityCtrl.text.trim()
      ..postalCode = _postalCtrl.text.trim()
      ..mobileNumber = _mobileCtrl.text.trim()
      ..email = _emailCtrl.text.trim()
      ..altPhone = _altPhoneCtrl.text.trim()
      ..idNumber = _idNumberCtrl.text.trim()
      ..occupation = _occupationCtrl.text.trim()
      ..employerName = _employerCtrl.text.trim()
      ..loginPassword = _passwordCtrl.text
      ..confirmPassword = _confirmPasswordCtrl.text
      ..transactionPin = _pinCtrl.text.trim()
      ..confirmPin = _confirmPinCtrl.text.trim()
      ..customQuestion1 = _customQ1Ctrl.text.trim()
      ..answer1 = _answer1Ctrl.text.trim()
      ..customQuestion2 = _customQ2Ctrl.text.trim()
      ..answer2 = _answer2Ctrl.text.trim();
  }

  String? _validateStep(int step) {
    _syncDraftFromControllers();
    switch (step) {
      case 1:
        if (_draft.firstName.length < 2) return 'Enter your first name.';
        if (_draft.lastName.length < 2) return 'Enter your last name.';
        if (_draft.dateOfBirth == null) return 'Select your date of birth.';
        if (_draft.residentialAddress.length < 4) {
          return 'Enter your residential address.';
        }
        if (_draft.city.length < 2) return 'Enter your city or town.';
        return null;
      case 2:
        if (!RegExp(r'^0\d{9}$').hasMatch(_draft.mobileNumber)) {
          return 'Enter a 10-digit Ghana mobile number starting with 0.';
        }
        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_draft.email)) {
          return 'Enter a valid email address.';
        }
        if (!_draft.emailVerified) {
          return 'Complete simulated email OTP verification first.';
        }
        if (!_draft.phoneVerified) {
          return 'Complete simulated phone OTP verification first.';
        }
        return null;
      case 3:
        if (_draft.idNumber.length < 5) {
          return 'Enter a valid ${_draft.idType} number.';
        }
        if (!_draft.documentCaptured) {
          return 'Complete the simulated document capture step.';
        }
        if (!_draft.selfieCaptured) {
          return 'Complete the simulated selfie capture step.';
        }
        if (_draft.verificationStatus != IdVerificationStatus.verified) {
          return 'Run simulated verification until status is Successful.';
        }
        return null;
      case 4:
        if (_draft.occupation.length < 2) return 'Enter your occupation.';
        return null;
      case 5:
        if (_draft.loginPassword.length < 8) {
          return 'Create a password with at least 8 characters.';
        }
        if (_draft.loginPassword != _draft.confirmPassword) {
          return 'Passwords do not match.';
        }
        if (_draft.transactionPin.length != 4) {
          return 'Enter a 4-digit transaction PIN.';
        }
        if (isWeakDemoPin(_draft.transactionPin)) {
          return 'Choose a stronger PIN (avoid 1234, 0000, repeats, or years).';
        }
        if (_draft.transactionPin != _draft.confirmPin) {
          return 'Transaction PINs do not match.';
        }
        if (_draft.effectiveQuestion1.length < 5 || _draft.answer1.length < 2) {
          return 'Complete security question 1 and its answer.';
        }
        if (_draft.effectiveQuestion2.length < 5 || _draft.answer2.length < 2) {
          return 'Complete security question 2 and its answer.';
        }
        return null;
      case 6:
        return null;
      case 7:
        if (!_draft.termsAccepted) {
          return 'Please accept the Terms, Privacy Notice, and data processing consent to continue.';
        }
        return null;
      default:
        return null;
    }
  }

  void _nextStep() {
    final err = _validateStep(_step);
    if (err != null) {
      setState(() => _stepError = err);
      return;
    }
    setState(() {
      _stepError = null;
      if (_returningToReview && _step >= 1 && _step <= 7) {
        _returningToReview = false;
        _step = 8;
      } else {
        _step = (_step + 1).clamp(0, 9);
      }
    });
  }

  void _prevStep() {
    setState(() {
      _stepError = null;
      if (_returningToReview) {
        _returningToReview = false;
        _step = 8;
      } else if (_step > 0) {
        _step -= 1;
      }
    });
  }

  void _editSection(int targetStep) {
    setState(() {
      _stepError = null;
      _returningToReview = true;
      _step = targetStep;
    });
  }

  Future<void> _completeRegistration() async {
    _syncDraftFromControllers();
    setState(() {
      _submitting = true;
      _stepError = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      // Data minimisation (Ghana Data Protection Act, Act 843): send ONLY
      // minimal required fields to backend /v1/auth/register.
      final challengeId = await auth.register(
        fullName: _draft.fullName,
        mobileNumber: _draft.mobileNumber,
        region: _draft.region,
        pin: _draft.transactionPin,
        consentAccepted: _draft.termsAccepted,
      );

      String? otpCode;
      if (AppConfig.devToolsEnabled) {
        otpCode = await auth.fetchLatestDevOtp(
          challengeId: challengeId,
          mobile: _draft.mobileNumber,
        );
      }
      if (otpCode == null || otpCode.isEmpty) {
        // Fallback: ask the user to enter the OTP via the existing OTP screen.
        if (!mounted) return;
        setState(() => _submitting = false);
        setState(() {
          _stepError =
              'Registration initiated. Enable dev OTP tools or verify your OTP to continue.';
        });
        return;
      }

      await auth.verifyRegistrationOtp(
        challengeId: challengeId,
        otpCode: otpCode,
        promptBiometricsLater: true,
      );

      // Persist selected simulated account type locally for display.
      await ref
          .read(tokenStorageProvider)
          .savePreferredAccountType(_draft.accountType);

      // Read newly created Everyday Account summary from backend.
      final accts =
          await ref.read(apiClientProvider).get('/v1/accounts')
              as List<dynamic>;
      if (accts.isNotEmpty) {
        final first = accts.first as Map<String, dynamic>;
        _draft.generatedAccountMasked =
            (first['account_number_masked'] ?? '••••').toString();
        _draft.generatedAccountNumber = _draft.generatedAccountMasked;
        _draft.generatedOpeningBalancePesewas =
            (first['available_balance_pesewas'] as num?)?.toInt() ?? 0;
      } else {
        _draft.generatedAccountNumber =
            '•••• ${_draft.mobileNumber.substring(_draft.mobileNumber.length - 4)}';
      }

      if (!mounted) return;
      setState(() {
        _submitting = false;
        _step = 9;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _stepError = e.detail;
        });
      }
    }
  }

  String _formatDate(DateTime? d) {
    if (d == null) return 'Tap to select date';
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showProgress = _step >= 1 && _step <= 8;

    return EmberWaveAuthScaffold(
      appBar: _step == 9
          ? null
          : AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  if (_step == 0) {
                    context.canPop() ? context.pop() : context.go('/sign-in');
                  } else {
                    _prevStep();
                  }
                },
              ),
              title: Text(showProgress ? _stepTitles[_step] : 'Open Account'),
            ),
      child: Column(
        children: [
          if (showProgress)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Step $_step of $_totalFormSteps',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? EmberColors.brandInkDark
                              : EmberColors.brandInk,
                        ),
                      ),
                      Text(
                        '${((_step / _totalFormSteps) * 100).round()}% complete',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _step / _totalFormSteps,
                      minHeight: 7,
                      backgroundColor: isDark
                          ? EmberColors.darkSurface2
                          : const Color(0xFFDCE6F7),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        EmberColors.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              child: SingleChildScrollView(
                key: ValueKey('onboarding-step-$_step'),
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStepContent(context),
                    if (_stepError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: EmberColors.failedBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _stepError!,
                          style: const TextStyle(
                            color: EmberColors.failedInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (_step >= 1 && _step <= 7) ...[
                      const SizedBox(height: 20),
                      EmberGradientButton(
                        onPressed: _nextStep,
                        child: Text(
                          _returningToReview
                              ? 'Save & Return to Review'
                              : 'Continue',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepContent(BuildContext context) {
    return switch (_step) {
      0 => _buildWelcome(context),
      1 => _buildPersonalInfo(context),
      2 => _buildContactInfo(context),
      3 => _buildIdentityVerification(context),
      4 => _buildEmploymentProfile(context),
      5 => _buildSecuritySetup(context),
      6 => _buildAccountPreferences(context),
      7 => _buildTermsConsent(context),
      8 => _buildFinalReview(context),
      _ => _buildSuccess(context),
    };
  }

  Widget _infoBanner(String text, {bool warning = false}) {
    final bg = warning ? EmberColors.warnBg : EmberColors.brandTint;
    final fg = warning ? EmberColors.warnInk : EmberColors.brandInk;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.info_outline_rounded : Icons.verified_user_outlined,
            size: 18,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, color: fg, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcome(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const EmberBrandHeader(markHeight: 80, wordmarkSize: 32),
        const SizedBox(height: 22),
        Text(
          'Welcome to Ember Bank',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Open your simulated demonstration banking account in a few guided steps.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: const [
                _IntroItem(Icons.person_outline, 'Personal & contact details'),
                SizedBox(height: 10),
                _IntroItem(
                  Icons.badge_outlined,
                  'Simulated Ghana Card / ID check',
                ),
                SizedBox(height: 10),
                _IntroItem(
                  Icons.work_outline,
                  'Employment & account preferences',
                ),
                SizedBox(height: 10),
                _IntroItem(
                  Icons.lock_outline,
                  'Password, PIN & security setup',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _infoBanner(
          'Estimated completion time: about 3–5 minutes. This is an HCI demo — use simulated details only.',
        ),
        const SizedBox(height: 24),
        EmberGradientButton(
          key: const ValueKey('onboarding-start-button'),
          onPressed: () => setState(() => _step = 1),
          child: const Text('Start'),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => context.go('/sign-in'),
          child: const Text('Return to Login'),
        ),
      ],
    );
  }

  Widget _buildPersonalInfo(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoBanner(
          'Enter simulated personal information to personalize your demo account.',
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('ob-first-name'),
          controller: _firstNameCtrl,
          decoration: const InputDecoration(labelText: 'First name *'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _middleNameCtrl,
          decoration: const InputDecoration(
            labelText: 'Middle name (optional)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-last-name'),
          controller: _lastNameCtrl,
          decoration: const InputDecoration(labelText: 'Last name *'),
        ),
        const SizedBox(height: 12),
        InkWell(
          key: const ValueKey('ob-dob'),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _draft.dateOfBirth ?? DateTime(2000, 5, 15),
              firstDate: DateTime(1920),
              lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
            );
            if (picked != null) setState(() => _draft.dateOfBirth = picked);
          },
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Date of birth *',
              suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
            ),
            child: Text(_formatDate(_draft.dateOfBirth)),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.gender,
          items: ['Prefer not to say', 'Female', 'Male', 'Other']
              .map(
                (g) => DropdownMenuItem(
                  value: g,
                  child: Text(g, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _draft.gender = v ?? _draft.gender),
          decoration: const InputDecoration(labelText: 'Gender (optional)'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.nationality,
          items:
              [
                    'Ghanaian',
                    'Nigerian',
                    'Ivorian',
                    'Togolese',
                    'British',
                    'Other',
                  ]
                  .map(
                    (n) => DropdownMenuItem(
                      value: n,
                      child: Text(n, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
          onChanged: (v) =>
              setState(() => _draft.nationality = v ?? _draft.nationality),
          decoration: const InputDecoration(labelText: 'Nationality *'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.countryOfResidence,
          items:
              [
                    'Ghana',
                    'Nigeria',
                    "Côte d'Ivoire",
                    'Togo',
                    'United Kingdom',
                    'Other',
                  ]
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(c, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
          onChanged: (v) => setState(
            () => _draft.countryOfResidence = v ?? _draft.countryOfResidence,
          ),
          decoration: const InputDecoration(
            labelText: 'Country of residence *',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-address'),
          controller: _addressCtrl,
          decoration: const InputDecoration(labelText: 'Residential address *'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-city'),
          controller: _cityCtrl,
          decoration: const InputDecoration(labelText: 'City / Town *'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.region,
          items: kGhanaRegions
              .map(
                (r) => DropdownMenuItem(
                  value: r,
                  child: Text(r, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _draft.region = v ?? _draft.region),
          decoration: const InputDecoration(labelText: 'Region / State *'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _postalCtrl,
          decoration: const InputDecoration(
            labelText: 'Postal address / Digital code (optional)',
            hintText: 'e.g. GA-183-9022',
          ),
        ),
      ],
    );
  }

  Widget _buildContactInfo(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoBanner(
          'Simulated verification only — no real SMS or email is sent in this demonstration.',
          warning: true,
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('ob-mobile'),
          controller: _mobileCtrl,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Mobile phone number *',
            hintText: '0241234567',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ob-email'),
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email address *',
            hintText: 'name@example.com',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _altPhoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Alternative phone number (optional)',
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Email OTP (Simulated)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (_draft.emailVerified)
                      const StatusBadge(status: 'COMPLETED'),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('ob-send-email-otp'),
                  onPressed: () {
                    setState(() {
                      _draft.emailOtpSent = true;
                      _emailOtpCtrl.text = OnboardingDraft.simulatedEmailOtp;
                    });
                  },
                  child: Text(
                    _draft.emailOtpSent
                        ? 'Demo code: ${OnboardingDraft.simulatedEmailOtp} (Resend)'
                        : 'Send simulated email code',
                  ),
                ),
                if (_draft.emailOtpSent && !_draft.emailVerified) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _emailOtpCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '6-digit code',
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('ob-verify-email-otp'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(88, 48),
                        ),
                        onPressed: () {
                          if (_emailOtpCtrl.text.trim() ==
                              OnboardingDraft.simulatedEmailOtp) {
                            setState(() {
                              _draft.emailVerified = true;
                              _stepError = null;
                            });
                          } else {
                            setState(
                              () => _stepError =
                                  'Enter simulated email code ${OnboardingDraft.simulatedEmailOtp}.',
                            );
                          }
                        },
                        child: const Text('Verify'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Phone OTP (Simulated)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (_draft.phoneVerified)
                      const StatusBadge(status: 'COMPLETED'),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('ob-send-phone-otp'),
                  onPressed: () {
                    setState(() {
                      _draft.phoneOtpSent = true;
                      _phoneOtpCtrl.text = OnboardingDraft.simulatedPhoneOtp;
                    });
                  },
                  child: Text(
                    _draft.phoneOtpSent
                        ? 'Demo code: ${OnboardingDraft.simulatedPhoneOtp} (Resend)'
                        : 'Send simulated SMS code',
                  ),
                ),
                if (_draft.phoneOtpSent && !_draft.phoneVerified) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneOtpCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '6-digit code',
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('ob-verify-phone-otp'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(88, 48),
                        ),
                        onPressed: () {
                          if (_phoneOtpCtrl.text.trim() ==
                              OnboardingDraft.simulatedPhoneOtp) {
                            setState(() {
                              _draft.phoneVerified = true;
                              _stepError = null;
                            });
                          } else {
                            setState(
                              () => _stepError =
                                  'Enter simulated SMS code ${OnboardingDraft.simulatedPhoneOtp}.',
                            );
                          }
                        },
                        child: const Text('Verify'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIdentityVerification(BuildContext context) {
    final statusText = switch (_draft.verificationStatus) {
      IdVerificationStatus.pending => 'Pending verification',
      IdVerificationStatus.verified => 'Verification successful',
      IdVerificationStatus.unsuccessful => 'Verification unsuccessful',
    };
    final badgeStatus = switch (_draft.verificationStatus) {
      IdVerificationStatus.pending => 'PENDING',
      IdVerificationStatus.verified => 'SUCCESSFUL',
      IdVerificationStatus.unsuccessful => 'FAILED',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoBanner(
          'Simulated HCI identity check — not legally valid KYC. Do not upload real ID documents.',
          warning: true,
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.idType,
          items: kIdTypes
              .map(
                (t) => DropdownMenuItem(
                  value: t,
                  child: Text(t, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _draft.idType = v ?? _draft.idType),
          decoration: const InputDecoration(
            labelText: 'Identification document type *',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-id-number'),
          controller: _idNumberCtrl,
          decoration: InputDecoration(
            labelText: '${_draft.idType} number *',
            hintText: _draft.idType == 'Ghana Card'
                ? 'GHA-000000000-0 (simulated)'
                : 'Enter demo document number',
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _draft.idExpiryDate ?? DateTime(2030, 12, 31),
              firstDate: DateTime.now(),
              lastDate: DateTime(2045),
            );
            if (picked != null) setState(() => _draft.idExpiryDate = picked);
          },
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Document expiry date (optional)',
              suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
            ),
            child: Text(_formatDate(_draft.idExpiryDate)),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('ob-capture-doc'),
                  onPressed: () =>
                      setState(() => _draft.documentCaptured = true),
                  icon: Icon(
                    _draft.documentCaptured
                        ? Icons.check_circle_rounded
                        : Icons.upload_file_outlined,
                    color: _draft.documentCaptured
                        ? EmberColors.successInk
                        : null,
                  ),
                  label: Text(
                    _draft.documentCaptured
                        ? 'Demo document captured'
                        : 'Simulate document upload / capture',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('ob-capture-selfie'),
                  onPressed: () => setState(() => _draft.selfieCaptured = true),
                  icon: Icon(
                    _draft.selfieCaptured
                        ? Icons.check_circle_rounded
                        : Icons.camera_alt_outlined,
                    color: _draft.selfieCaptured ? EmberColors.successInk : null,
                  ),
                  label: Text(
                    _draft.selfieCaptured
                        ? 'Demo selfie captured'
                        : 'Simulate selfie verification',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      statusText,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    StatusBadge(status: badgeStatus),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: const ValueKey('ob-verify-id-success'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(150, 44),
                      ),
                      onPressed:
                          (_draft.documentCaptured && _draft.selfieCaptured)
                          ? () => setState(() {
                              _draft.verificationStatus =
                                  IdVerificationStatus.verified;
                              _stepError = null;
                            })
                          : null,
                      child: const Text('Simulate Verification'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _draft.verificationStatus =
                            IdVerificationStatus.unsuccessful;
                      }),
                      child: const Text('Preview Failure'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmploymentProfile(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.employmentStatus,
          items: kEmploymentStatuses
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(s, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(
            () => _draft.employmentStatus = v ?? _draft.employmentStatus,
          ),
          decoration: const InputDecoration(labelText: 'Employment status *'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-occupation'),
          controller: _occupationCtrl,
          decoration: const InputDecoration(
            labelText: 'Occupation *',
            hintText: 'e.g. Software Developer, Student',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _employerCtrl,
          decoration: const InputDecoration(
            labelText: 'Employer / Institution (optional)',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.monthlyIncomeRange,
          items: kIncomeRanges
              .map(
                (r) => DropdownMenuItem(
                  value: r,
                  child: Text(r, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(
            () => _draft.monthlyIncomeRange = v ?? _draft.monthlyIncomeRange,
          ),
          decoration: const InputDecoration(
            labelText: 'Monthly income range *',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.sourceOfFunds,
          items: kSourcesOfFunds
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(s, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) =>
              setState(() => _draft.sourceOfFunds = v ?? _draft.sourceOfFunds),
          decoration: const InputDecoration(labelText: 'Source of funds *'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.accountPurpose,
          items: kAccountPurposes
              .map(
                (p) => DropdownMenuItem(
                  value: p,
                  child: Text(p, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(
            () => _draft.accountPurpose = v ?? _draft.accountPurpose,
          ),
          decoration: const InputDecoration(
            labelText: 'Purpose of opening account *',
          ),
        ),
      ],
    );
  }

  Widget _buildSecuritySetup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('ob-password'),
          controller: _passwordCtrl,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Create login password (min 8 chars) *',
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-confirm-password'),
          controller: _confirmPasswordCtrl,
          obscureText: _obscurePassword,
          decoration: const InputDecoration(labelText: 'Confirm password *'),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('ob-pin'),
          controller: _pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Create 4-digit transaction PIN *',
            helperText:
                'Used to sign in and approve transactions. Avoid 1234 or 0000.',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('ob-confirm-pin'),
          controller: _confirmPinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Confirm 4-digit transaction PIN *',
            counterText: '',
          ),
        ),
        const SizedBox(height: 16),
        _infoBanner(
          'Security questions are supplemental recovery hints in this demo and are not equivalent to strong authentication.',
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.question1,
          items: kSecurityQuestions
              .map(
                (q) => DropdownMenuItem(
                  value: q,
                  child: Text(q, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) =>
              setState(() => _draft.question1 = v ?? _draft.question1),
          decoration: const InputDecoration(labelText: 'Security question 1 *'),
        ),
        if (_draft.question1 == 'Custom question...') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _customQ1Ctrl,
            decoration: const InputDecoration(labelText: 'Custom question 1 *'),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ob-answer-1'),
          controller: _answer1Ctrl,
          obscureText: _obscureA1,
          decoration: InputDecoration(
            labelText: 'Answer 1 (masked) *',
            suffixIcon: IconButton(
              icon: Icon(
                _obscureA1
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => _obscureA1 = !_obscureA1),
            ),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.question2,
          items: kSecurityQuestions
              .map(
                (q) => DropdownMenuItem(
                  value: q,
                  child: Text(q, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) =>
              setState(() => _draft.question2 = v ?? _draft.question2),
          decoration: const InputDecoration(labelText: 'Security question 2 *'),
        ),
        if (_draft.question2 == 'Custom question...') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _customQ2Ctrl,
            decoration: const InputDecoration(labelText: 'Custom question 2 *'),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ob-answer-2'),
          controller: _answer2Ctrl,
          obscureText: _obscureA2,
          decoration: InputDecoration(
            labelText: 'Answer 2 (masked) *',
            suffixIcon: IconButton(
              icon: Icon(
                _obscureA2
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => _obscureA2 = !_obscureA2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAccountPreferences(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoBanner(
          'All account types and balances in this demo are simulated.',
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.accountType,
          items: kSimulatedAccountTypes
              .map(
                (t) => DropdownMenuItem(
                  value: t,
                  child: Text(t, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) =>
              setState(() => _draft.accountType = v ?? _draft.accountType),
          decoration: const InputDecoration(
            labelText: 'Preferred account type *',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.currency,
          items: ['GHS (Ghanaian Cedis)', 'USD (Demo display only)']
              .map(
                (c) => DropdownMenuItem(
                  value: c.startsWith('GHS') ? 'GHS' : 'USD',
                  child: Text(c, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _draft.currency = v ?? 'GHS'),
          decoration: const InputDecoration(labelText: 'Preferred currency *'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _draft.communicationMethod,
          items: ['In-app & SMS', 'Email', 'Both']
              .map(
                (m) => DropdownMenuItem(
                  value: m,
                  child: Text(m, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => setState(
            () => _draft.communicationMethod = v ?? _draft.communicationMethod,
          ),
          decoration: const InputDecoration(
            labelText: 'Preferred communication method',
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Transaction alerts'),
                value: _draft.notifyTransactions,
                onChanged: (v) => setState(() => _draft.notifyTransactions = v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Security alerts'),
                value: _draft.notifySecurityAlerts,
                onChanged: (v) =>
                    setState(() => _draft.notifySecurityAlerts = v),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Product updates'),
                value: _draft.notifyUpdates,
                onChanged: (v) => setState(() => _draft.notifyUpdates = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTermsConsent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Summary',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Text('Applicant: ${_draft.fullName}'),
                Text('Mobile: ${_draft.mobileNumber}'),
                Text('Account: ${_draft.accountType} (${_draft.currency})'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Privacy Notice & Data Processing Consent',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                SizedBox(height: 6),
                Text(
                  'In accordance with Ghana Data Protection Act (2012, Act 843) '
                  'data minimisation principles, only your name, mobile number, '
                  'region, consent timestamp, and hashed 4-digit PIN are saved '
                  'on the demonstration backend. Extended KYC, ID document, and '
                  'income entries remain simulated locally for this HCI demo.',
                  style: TextStyle(fontSize: 13, height: 1.35),
                ),
                SizedBox(height: 10),
                Text(
                  'Terms & Conditions',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                SizedBox(height: 6),
                Text(
                  'Ember Bank is a fictional educational project. No real bank '
                  'accounts, deposits, or legally valid KYC verifications are created.',
                  style: TextStyle(fontSize: 13, height: 1.35),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          key: const ValueKey('ob-terms-checkbox'),
          value: _draft.termsAccepted,
          onChanged: (v) => setState(() => _draft.termsAccepted = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'I have read and accept the Terms & Conditions, Privacy Notice, and simulated data processing consent.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildFinalReview(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _reviewCard(
          title: 'Personal Details',
          step: 1,
          rows: [
            ('Full name', _draft.fullName),
            ('Date of birth', _formatDate(_draft.dateOfBirth)),
            ('Nationality', _draft.nationality),
            (
              'Address',
              '${_draft.residentialAddress}, ${_draft.city}, ${_draft.region}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        _reviewCard(
          title: 'Contact Details',
          step: 2,
          rows: [
            ('Mobile', '${_draft.mobileNumber} (Verified - Simulated)'),
            ('Email', '${_draft.email} (Verified - Simulated)'),
          ],
        ),
        const SizedBox(height: 10),
        _reviewCard(
          title: 'Identification',
          step: 3,
          rows: [
            ('Document type', _draft.idType),
            ('Number', _draft.idNumber),
            ('Status', 'Verification successful (Simulated)'),
          ],
        ),
        const SizedBox(height: 10),
        _reviewCard(
          title: 'Employment & Profile',
          step: 4,
          rows: [
            ('Status', _draft.employmentStatus),
            ('Occupation', _draft.occupation),
            ('Income range', _draft.monthlyIncomeRange),
          ],
        ),
        const SizedBox(height: 10),
        _reviewCard(
          title: 'Security Setup',
          step: 5,
          rows: [
            ('Login password', '•••••••• (Configured)'),
            ('Transaction PIN', '•••• (Configured)'),
            ('Security questions', '2 configured (masked)'),
          ],
        ),
        const SizedBox(height: 10),
        _reviewCard(
          title: 'Account Preferences',
          step: 6,
          rows: [
            ('Account type', _draft.accountType),
            ('Currency', _draft.currency),
            ('Communication', _draft.communicationMethod),
          ],
        ),
        const SizedBox(height: 20),
        EmberGradientButton(
          key: const ValueKey('ob-complete-button'),
          onPressed: _submitting ? null : _completeRegistration,
          loading: _submitting,
          child: const Text('Complete Registration'),
        ),
      ],
    );
  }

  Widget _reviewCard({
    required String title,
    required int step,
    required List<(String, String)> rows,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextButton(
                  onPressed: () => _editSection(step),
                  child: const Text('Edit'),
                ),
              ],
            ),
            for (final (k, v) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      k,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        v,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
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

  Widget _buildSuccess(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        const EmberBrandHeader(markHeight: 68, wordmarkSize: 28),
        const SizedBox(height: 22),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.4, end: 1.0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutBack,
          builder: (_, val, child) => Transform.scale(scale: val, child: child),
          child: Center(
            child: Container(
              width: 78,
              height: 78,
              decoration: const BoxDecoration(
                color: EmberColors.successBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 46,
                color: EmberColors.successInk,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Welcome, ${_draft.firstName}!',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your Ember Bank demonstration account is ready.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _summaryRow('Account holder', _draft.fullName),
                _summaryRow('Account type', _draft.accountType),
                _summaryRow(
                  'Demo account number',
                  _draft.generatedAccountNumber.isNotEmpty
                      ? _draft.generatedAccountNumber
                      : '•••• 0000',
                ),
                _summaryRow(
                  'Opening balance',
                  formatPesewas(_draft.generatedOpeningBalancePesewas),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _infoBanner(
          'Demonstration Account — simulated funds and customer data only. No real money or KYC verification is involved.',
          warning: true,
        ),
        const SizedBox(height: 24),
        EmberGradientButton(
          key: const ValueKey('ob-go-dashboard'),
          onPressed: () => context.go('/home'),
          child: const Text('Go to My Dashboard'),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroItem extends StatelessWidget {
  const _IntroItem(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: EmberColors.brand, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
