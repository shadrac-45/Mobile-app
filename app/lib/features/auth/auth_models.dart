class UserPreferences {
  const UserPreferences({
    this.theme = 'light',
    this.textScale = '1',
    this.reduceTransparency = false,
    this.reduceMotion = false,
    this.hideBalanceOnSignin = false,
    this.alertsEnabled = true,
  });

  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    return UserPreferences(
      theme: (json['theme'] ?? 'light').toString(),
      textScale: (json['text_scale'] ?? '1').toString(),
      reduceTransparency: json['reduce_transparency'] == true,
      reduceMotion: json['reduce_motion'] == true,
      hideBalanceOnSignin: json['hide_balance_on_signin'] == true,
      alertsEnabled: json['alerts_enabled'] != false,
    );
  }

  final String theme;
  final String textScale;
  final bool reduceTransparency;
  final bool reduceMotion;
  final bool hideBalanceOnSignin;
  final bool alertsEnabled;
}

class CustomerProfile {
  const CustomerProfile({
    required this.id,
    required this.fullName,
    required this.mobileNumber,
    required this.email,
    required this.region,
    required this.preferences,
  });

  factory CustomerProfile.fromJson(Map<String, dynamic> json) {
    return CustomerProfile(
      id: (json['id'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      mobileNumber: (json['mobile_number'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      region: (json['region'] ?? '').toString(),
      preferences: UserPreferences.fromJson(
        (json['preferences'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  final String id;
  final String fullName;
  final String mobileNumber;
  final String email;
  final String region;
  final UserPreferences preferences;

  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isNotEmpty && parts.first.isNotEmpty ? parts.first : 'there';
  }
}

class AccountSummary {
  const AccountSummary({
    required this.id,
    required this.accountName,
    required this.accountNumberMasked,
    required this.accountType,
    required this.status,
    required this.currency,
    required this.postedBalancePesewas,
    required this.activeHoldsPesewas,
    required this.availableBalancePesewas,
  });

  factory AccountSummary.fromJson(Map<String, dynamic> json) {
    return AccountSummary(
      id: (json['id'] ?? '').toString(),
      accountName: (json['account_name'] ?? '').toString(),
      accountNumberMasked: (json['account_number_masked'] ?? '').toString(),
      accountType: (json['account_type'] ?? 'EVERYDAY').toString(),
      status: (json['status'] ?? 'ACTIVE').toString(),
      currency: (json['currency'] ?? 'GHS').toString(),
      postedBalancePesewas: (json['posted_balance_pesewas'] as num?)?.toInt() ?? 0,
      activeHoldsPesewas: (json['active_holds_pesewas'] as num?)?.toInt() ?? 0,
      availableBalancePesewas:
          (json['available_balance_pesewas'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String accountName;
  final String accountNumberMasked;
  final String accountType;
  final String status;
  final String currency;
  final int postedBalancePesewas;
  final int activeHoldsPesewas;
  final int availableBalancePesewas;
}

class OtpFlowArgs {
  const OtpFlowArgs({
    required this.purpose,
    required this.challengeId,
    required this.mobileNumber,
  });

  final String purpose; // REGISTER | DEVICE_BIND | PIN_RESET
  final String challengeId;
  final String mobileNumber;
}

class SignInResult {
  const SignInResult({required this.otpRequired, this.challengeId});

  final bool otpRequired;
  final String? challengeId;
}
