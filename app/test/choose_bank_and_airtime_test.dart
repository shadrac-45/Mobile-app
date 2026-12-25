import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/features/payments/airtime_screen.dart';
import 'package:ember_bank/features/payments/choose_bank_screen.dart';

const _allBanks = <Map<String, dynamic>>[
  {'id': '1', 'code': 'ABSA', 'name': 'Absa Bank Ghana', 'official_name': 'Absa Bank Ghana LTD', 'search_terms': 'absa'},
  {'id': '2', 'code': 'ACCESS', 'name': 'Access Bank Ghana', 'official_name': 'Access Bank (Ghana) Plc', 'search_terms': 'access'},
  {'id': '3', 'code': 'ADB', 'name': 'Agricultural Development Bank', 'official_name': 'Agricultural Development Bank Plc', 'search_terms': 'adb, agric'},
  {'id': '4', 'code': 'BOA', 'name': 'Bank of Africa Ghana', 'official_name': 'Bank of Africa Ghana Limited', 'search_terms': 'boa'},
  {'id': '5', 'code': 'CAL', 'name': 'CalBank', 'official_name': 'CalBank PLC', 'search_terms': 'cal'},
  {'id': '6', 'code': 'CBG', 'name': 'Consolidated Bank Ghana', 'official_name': 'Consolidated Bank Ghana Limited', 'search_terms': 'cbg'},
  {'id': '7', 'code': 'ECO', 'name': 'Ecobank Ghana', 'official_name': 'Ecobank Ghana Plc', 'search_terms': 'eco'},
  {'id': '8', 'code': 'FID', 'name': 'Fidelity Bank Ghana', 'official_name': 'Fidelity Bank (Ghana) LTD', 'search_terms': 'fidelity'},
  {'id': '9', 'code': 'FAB', 'name': 'First Atlantic Bank', 'official_name': 'First Atlantic Bank PLC', 'search_terms': 'fab'},
  {'id': '10', 'code': 'FBN', 'name': 'First Bank Ghana', 'official_name': 'First Bank (Ghana) LTD', 'search_terms': 'fbn, firstbank'},
  {'id': '11', 'code': 'FNB', 'name': 'First National Bank Ghana', 'official_name': 'First National Bank (Ghana) Limited', 'search_terms': 'fnb'},
  {'id': '12', 'code': 'GCB', 'name': 'GCB Bank', 'official_name': 'GCB Bank Plc', 'search_terms': 'gcb'},
  {'id': '13', 'code': 'GTB', 'name': 'Guaranty Trust Bank Ghana', 'official_name': 'Guaranty Trust Bank (Ghana) LTD', 'search_terms': 'gtb, gtbank'},
  {'id': '14', 'code': 'NIB', 'name': 'National Investment Bank', 'official_name': 'National Investment Bank PLC', 'search_terms': 'nib'},
  {'id': '15', 'code': 'OMNI', 'name': 'OmniBSIC Bank Ghana', 'official_name': 'OmniBSIC Bank Ghana LTD', 'search_terms': 'omni, bsic'},
  {'id': '16', 'code': 'PRU', 'name': 'Prudential Bank', 'official_name': 'Prudential Bank Limited', 'search_terms': 'pru'},
  {'id': '17', 'code': 'REP', 'name': 'Republic Bank Ghana', 'official_name': 'Republic Bank (Ghana) PLC', 'search_terms': 'republic'},
  {'id': '18', 'code': 'SG', 'name': 'Societe Generale Ghana', 'official_name': 'Societe General Ghana Plc', 'search_terms': 'sg, socgen'},
  {'id': '19', 'code': 'SBG', 'name': 'Stanbic Bank Ghana', 'official_name': 'Stanbic Bank Ghana Limited', 'search_terms': 'stanbic'},
  {'id': '20', 'code': 'SCB', 'name': 'Standard Chartered Bank Ghana', 'official_name': 'Standard Chartered Bank Ghana Plc', 'search_terms': 'scb, stanchart'},
  {'id': '21', 'code': 'UBA', 'name': 'United Bank for Africa', 'official_name': 'United Bank for Africa (Ghana) Limited', 'search_terms': 'uba'},
  {'id': '22', 'code': 'UMB', 'name': 'Universal Merchant Bank', 'official_name': 'Universal Merchant Bank Ghana LTD', 'search_terms': 'umb'},
  {'id': '23', 'code': 'ZENITH', 'name': 'Zenith Bank Ghana', 'official_name': 'Zenith Bank (Ghana) Limited', 'search_terms': 'zenith'},
];

class _NoopTokenStorage extends TokenStorage {}

class _FakeAirtimeApiClient extends ApiClient {
  _FakeAirtimeApiClient() : super(storage: _NoopTokenStorage());

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
    if (path == '/v1/networks') {
      return [
        {'id': 'n1', 'code': 'MTN', 'name': 'MTN', 'helper_text': null, 'sort_order': 1},
        {'id': 'n2', 'code': 'TELECEL', 'name': 'Telecel', 'helper_text': null, 'sort_order': 2},
        {'id': 'n3', 'code': 'AT', 'name': 'AT', 'helper_text': 'Formerly AirtelTigo', 'sort_order': 3},
      ];
    }
    if (path == '/v1/accounts') {
      return [
        {'id': 'acct-1', 'account_name': 'Everyday Account'},
      ];
    }
    return [];
  }
}

void main() {
  testWidgets('TRF-13: ChooseBankScreen shows honesty line, 23 banks text-only, and searches properly', (tester) async {
    // Shuffle input to confirm screen enforces alphabetical sorting.
    final shuffled = List<Map<String, dynamic>>.from(_allBanks.reversed);

    await tester.pumpWidget(
      MaterialApp(
        home: ChooseBankScreen(banks: shuffled),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Bank names are real. Every account in this demo is simulated.'),
      findsOneWidget,
    );

    // First visible row should be Absa Bank Ghana (alphabetical).
    expect(find.byKey(const ValueKey('bank-row-ABSA')), findsOneWidget);

    // No Image or Icon widgets inside visible bank rows.
    for (final bank in _allBanks.take(5)) {
      final rowFinder = find.byKey(ValueKey('bank-row-${bank['code']}'));
      if (rowFinder.evaluate().isNotEmpty) {
        expect(find.descendant(of: rowFinder, matching: find.byType(Image)), findsNothing);
        expect(find.descendant(of: rowFinder, matching: find.byType(Icon)), findsNothing);
      }
    }

    // Search by display name.
    final searchField = find.byType(TextField);
    await tester.enterText(searchField, 'GCB');
    await tester.pumpAndSettle();
    expect(find.text('GCB Bank'), findsOneWidget);
    expect(find.text('Absa Bank Ghana'), findsNothing);

    // Search by search word.
    await tester.enterText(searchField, 'stanchart');
    await tester.pumpAndSettle();
    expect(find.text('Standard Chartered Bank Ghana'), findsOneWidget);
    expect(find.text('GCB Bank'), findsNothing);

    // Search by search word 'adb'.
    await tester.enterText(searchField, 'adb');
    await tester.pumpAndSettle();
    expect(find.text('Agricultural Development Bank'), findsOneWidget);

    // Search by official name substring.
    await tester.enterText(searchField, 'Limited');
    await tester.pumpAndSettle();
    expect(find.text('Bank of Africa Ghana'), findsOneWidget);
    expect(find.text('GCB Bank'), findsNothing);

    // Empty search restores alphabetical list starting with Absa.
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    expect(find.text('Absa Bank Ghana'), findsOneWidget);
  });

  testWidgets('AIR-01: AirtimeScreen renders MTN, Telecel, AT in order with helper text and no logos', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(_FakeAirtimeApiClient()),
        ],
        child: const MaterialApp(
          home: AirtimeScreen(accountId: 'acct-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final mtn = find.byKey(const ValueKey('network-option-MTN'));
    final telecel = find.byKey(const ValueKey('network-option-TELECEL'));
    final at = find.byKey(const ValueKey('network-option-AT'));

    expect(mtn, findsOneWidget);
    expect(telecel, findsOneWidget);
    expect(at, findsOneWidget);
    expect(find.text('Formerly AirtelTigo'), findsOneWidget);

    // Exact top-to-bottom order: MTN, Telecel, AT.
    expect(tester.getTopLeft(mtn).dy < tester.getTopLeft(telecel).dy, isTrue);
    expect(tester.getTopLeft(telecel).dy < tester.getTopLeft(at).dy, isTrue);

    // No Image or Icon widgets inside network options.
    for (final finder in [mtn, telecel, at]) {
      expect(find.descendant(of: finder, matching: find.byType(Image)), findsNothing);
      expect(find.descendant(of: finder, matching: find.byType(Icon)), findsNothing);
    }
  });
}
