const List<String> kGhanaRegions = [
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
  'Bono East',
  'Ahafo',
  'Savannah',
  'North East',
  'Oti',
  'Western North',
];

const List<String> kIdTypes = [
  'Ghana Card',
  'National ID',
  'Passport',
  "Driver's Licence",
];

const List<String> kEmploymentStatuses = [
  'Employed (Full-time)',
  'Employed (Part-time)',
  'Self-employed / Business owner',
  'Student',
  'Retired',
  'Currently seeking work',
];

const List<String> kIncomeRanges = [
  'Under GH₵ 1,000',
  'GH₵ 1,000 – GH₵ 3,000',
  'GH₵ 3,001 – GH₵ 7,000',
  'GH₵ 7,001 – GH₵ 15,000',
  'Above GH₵ 15,000',
  'No regular income (Student / Dependent)',
];

const List<String> kSourcesOfFunds = [
  'Salary / Wages',
  'Business income',
  'Family support / Allowance',
  'Savings / Investments',
  'Pension',
  'Other',
];

const List<String> kAccountPurposes = [
  'Everyday banking & bills',
  'Personal savings',
  'Salary receipt',
  'Education & tuition',
  'Family transfers',
  'Small business expenses',
];

const List<String> kSecurityQuestions = [
  'What was the name of your first pet?',
  'What was the name of your childhood best friend?',
  'What was the name of your first school?',
  'What is the name of your favourite childhood teacher?',
  'What is your favourite childhood memory?',
  'Custom question...',
];

const List<String> kSimulatedAccountTypes = [
  'Savings account (Simulated)',
  'Current account (Simulated)',
];

const Set<String> kWeakPins = {
  '0000',
  '1111',
  '2222',
  '3333',
  '4444',
  '5555',
  '6666',
  '7777',
  '8888',
  '9999',
  '1234',
  '4321',
  '0123',
  '2345',
  '3456',
  '4567',
  '5678',
  '6789',
  '9876',
  '1122',
  '2580',
};

bool isWeakDemoPin(String pin) {
  if (pin.length != 4 || !RegExp(r'^\d{4}$').hasMatch(pin)) return true;
  if (kWeakPins.contains(pin)) return true;
  final year = int.tryParse(pin);
  if (year != null && year >= 1990 && year <= 2029) return true;
  return false;
}

enum IdVerificationStatus { pending, verified, unsuccessful }

/// Client-side onboarding draft for the HCI multi-step customer journey.
/// Only minimal required fields (name, mobile, region, consent, PIN) are
/// sent to `POST /v1/auth/register` per Ghana Data Protection Act data
/// minimisation rules; all extended KYC/profile steps remain simulated locally.
class OnboardingDraft {
  // Stage 1: Personal information
  String firstName = '';
  String middleName = '';
  String lastName = '';
  DateTime? dateOfBirth;
  String gender = 'Prefer not to say';
  String nationality = 'Ghanaian';
  String countryOfResidence = 'Ghana';
  String residentialAddress = '';
  String city = '';
  String region = kGhanaRegions.first;
  String postalCode = '';

  // Stage 2: Contact information (simulated OTP)
  String mobileNumber = '';
  String email = '';
  String altPhone = '';
  bool emailOtpSent = false;
  bool emailVerified = false;
  bool phoneOtpSent = false;
  bool phoneVerified = false;
  static const String simulatedEmailOtp = '482910';
  static const String simulatedPhoneOtp = '739204';

  // Stage 3: Identity verification (simulated HCI demo, not real KYC)
  String idType = kIdTypes.first;
  String idNumber = '';
  DateTime? idExpiryDate;
  bool documentCaptured = false;
  bool selfieCaptured = false;
  IdVerificationStatus verificationStatus = IdVerificationStatus.pending;

  // Stage 4: Employment & financial profile
  String employmentStatus = kEmploymentStatuses.first;
  String occupation = '';
  String employerName = '';
  String monthlyIncomeRange = kIncomeRanges[1];
  String sourceOfFunds = kSourcesOfFunds.first;
  String accountPurpose = kAccountPurposes.first;

  // Stage 5: Security setup
  String loginPassword = '';
  String confirmPassword = '';
  String transactionPin = '';
  String confirmPin = '';
  String question1 = kSecurityQuestions[0];
  String customQuestion1 = '';
  String answer1 = '';
  String question2 = kSecurityQuestions[2];
  String customQuestion2 = '';
  String answer2 = '';

  // Stage 6: Account preferences
  String accountType = kSimulatedAccountTypes.first;
  String communicationMethod = 'In-app & SMS';
  bool notifyTransactions = true;
  bool notifySecurityAlerts = true;
  bool notifyUpdates = false;
  String currency = 'GHS';

  // Stage 7: Terms & consent (MUST NOT be pre-checked)
  bool termsAccepted = false;

  // Stage 9: Generated demo account result
  String generatedAccountNumber = '';
  String generatedAccountMasked = '';
  int generatedOpeningBalancePesewas = 0;

  String get fullName {
    final parts = [
      firstName.trim(),
      middleName.trim(),
      lastName.trim(),
    ].where((p) => p.isNotEmpty).toList();
    return parts.join(' ');
  }

  String get effectiveQuestion1 =>
      question1 == 'Custom question...' ? customQuestion1.trim() : question1;

  String get effectiveQuestion2 =>
      question2 == 'Custom question...' ? customQuestion2.trim() : question2;
}
