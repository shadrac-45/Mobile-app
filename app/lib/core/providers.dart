import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/storage/token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(storage: ref.watch(tokenStorageProvider)),
);

final biometricServiceProvider = Provider<BiometricAuthService>(
  (ref) => BiometricAuthService(),
);
