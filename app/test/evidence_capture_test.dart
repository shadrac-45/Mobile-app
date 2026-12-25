import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/core/widgets/glass_component_gallery.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';
import 'package:ember_bank/features/auth/sign_in_screen.dart';
import 'package:ember_bank/features/auth/splash_screen.dart';
import 'package:ember_bank/features/history/history_screen.dart';
import 'package:ember_bank/features/home/home_shell.dart';
import 'package:ember_bank/features/payments/choose_bank_screen.dart';
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';
import 'package:ember_bank/features/payments/transfers_tab_screen.dart';
import 'package:ember_bank/features/settings/settings_screen.dart';

const bool _captureEnabled = bool.fromEnvironment('CAPTURE_EVIDENCE');
const String _phase = String.fromEnvironment('EVIDENCE_PHASE', defaultValue: 'after');

const _mockBanks = <Map<String, dynamic>>[
  {'id': 'b1', 'code': 'ABSA', 'name': 'Absa Bank Ghana', 'official_name': 'Absa Bank Ghana LTD', 'search_terms': 'absa'},
  {'id': 'b2', 'code': 'ACCESS', 'name': 'Access Bank Ghana', 'official_name': 'Access Bank (Ghana) Plc', 'search_terms': 'access'},
  {'id': 'b3', 'code': 'ADB', 'name': 'Agricultural Development Bank', 'official_name': 'Agricultural Development Bank Plc', 'search_terms': 'adb, agric'},
  {'id': 'b4', 'code': 'BOA', 'name': 'Bank of Africa Ghana', 'official_name': 'Bank of Africa Ghana Limited', 'search_terms': 'boa'},
  {'id': 'b5', 'code': 'CAL', 'name': 'CalBank', 'official_name': 'CalBank PLC', 'search_terms': 'cal'},
  {'id': 'b6', 'code': 'CBG', 'name': 'Consolidated Bank Ghana', 'official_name': 'Consolidated Bank Ghana Limited', 'search_terms': 'cbg'},
  {'id': 'b7', 'code': 'ECO', 'name': 'Ecobank Ghana', 'official_name': 'Ecobank Ghana Plc', 'search_terms': 'eco'},
  {'id': 'b8', 'code': 'FID', 'name': 'Fidelity Bank Ghana', 'official_name': 'Fidelity Bank (Ghana) LTD', 'search_terms': 'fidelity'},
  {'id': 'b9', 'code': 'FAB', 'name': 'First Atlantic Bank', 'official_name': 'First Atlantic Bank PLC', 'search_terms': 'fab'},
  {'id': 'b10', 'code': 'FBN', 'name': 'First Bank Ghana', 'official_name': 'First Bank (Ghana) LTD', 'search_terms': 'fbn, firstbank'},
  {'id': 'b11', 'code': 'FNB', 'name': 'First National Bank Ghana', 'official_name': 'First National Bank (Ghana) Limited', 'search_terms': 'fnb'},
  {'id': 'b12', 'code': 'GCB', 'name': 'GCB Bank', 'official_name': 'GCB Bank Plc', 'search_terms': 'gcb'},
  {'id': 'b13', 'code': 'GTB', 'name': 'Guaranty Trust Bank Ghana', 'official_name': 'Guaranty Trust Bank (Ghana) LTD', 'search_terms': 'gtb, gtbank'},
  {'id': 'b14', 'code': 'NIB', 'name': 'National Investment Bank', 'official_name': 'National Investment Bank PLC', 'search_terms': 'nib'},
  {'id': 'b15', 'code': 'OMNI', 'name': 'OmniBSIC Bank Ghana', 'official_name': 'OmniBSIC Bank Ghana LTD', 'search_terms': 'omni, bsic'},
  {'id': 'b16', 'code': 'PRU', 'name': 'Prudential Bank', 'official_name': 'Prudential Bank Limited', 'search_terms': 'pru'},
  {'id': 'b17', 'code': 'REP', 'name': 'Republic Bank Ghana', 'official_name': 'Republic Bank (Ghana) PLC', 'search_terms': 'republic'},
  {'id': 'b18', 'code': 'SG', 'name': 'Societe Generale Ghana', 'official_name': 'Societe General Ghana Plc', 'search_terms': 'sg, socgen'},
  {'id': 'b19', 'code': 'SBG', 'name': 'Stanbic Bank Ghana', 'official_name': 'Stanbic Bank Ghana Limited', 'search_terms': 'stanbic'},
  {'id': 'b20', 'code': 'SCB', 'name': 'Standard Chartered Bank Ghana', 'official_name': 'Standard Chartered Bank Ghana Plc', 'search_terms': 'scb, stanchart'},
  {'id': 'b21', 'code': 'UBA', 'name': 'United Bank for Africa', 'official_name': 'United Bank for Africa (Ghana) Limited', 'search_terms': 'uba'},
  {'id': 'b22', 'code': 'UMB', 'name': 'Universal Merchant Bank', 'official_name': 'Universal Merchant Bank Ghana LTD', 'search_terms': 'umb'},
  {'id': 'b23', 'code': 'ZENITH', 'name': 'Zenith Bank Ghana', 'official_name': 'Zenith Bank (Ghana) Limited', 'search_terms': 'zenith'},
];

class _MockStorage extends TokenStorage {
  @override
  Future<String?> readAccessToken() async => 'mock-access';
  @override
  Future<String?> readRefreshToken() async => 'mock-refresh';
}

class _MockApi extends ApiClient {
  _MockApi() : super(storage: _MockStorage());

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
    if (path == '/v1/me') {
      return {
        'id': 'u-alex',
        'full_name': 'Alex Mensah',
        'mobile_number': '0245550101',
        'region': 'Greater Accra',
        'preferences': {
          'theme': 'light',
          'text_scale': '1',
          'reduce_transparency': false,
          'reduce_motion': true,
          'hide_balance_on_signin': false,
          'alerts_enabled': true,
        },
      };
    }
    if (path == '/v1/accounts') {
      return [
        {
          'id': 'acct-1',
          'account_name': 'Everyday Account',
          'account_number_masked': '•••• 4756',
          'currency': 'GHS',
          'posted_balance_pesewas': 497950,
          'active_holds_pesewas': 15200,
          'available_balance_pesewas': 482750,
          'status': 'ACTIVE',
        },
      ];
    }
    if (path == '/v1/transactions') {
      return {
        'items': [
          {
            'transaction_id': 'tx-1',
            'reference': 'NB-TXN-88412',
            'kind': 'payment',
            'type_label': 'Online payment',
            'counterparty_name': 'QuickMart Online',
            'amount_pesewas': 32000,
            'status': 'SUCCESSFUL',
          },
          {
            'transaction_id': 'tx-2',
            'reference': 'NB-TXN-88390',
            'kind': 'received',
            'type_label': 'Received',
            'counterparty_name': 'Meridian Payroll',
            'amount_pesewas': 120000,
            'status': 'SUCCESSFUL',
          },
          {
            'transaction_id': 'tx-3',
            'reference': 'NB-TXN-88241',
            'kind': 'payment',
            'type_label': 'Electricity bill',
            'counterparty_name': 'Volta Power Co.',
            'amount_pesewas': 15000,
            'status': 'PENDING',
          },
          {
            'transaction_id': 'tx-4',
            'reference': 'NB-TXN-87905',
            'kind': 'transfer',
            'type_label': 'Transfer',
            'counterparty_name': 'Kofi Boateng',
            'amount_pesewas': 20000,
            'status': 'FAILED',
          },
        ],
        'has_more': false,
      };
    }
    if (path == '/v1/alerts') {
      return {
        'items': [
          {
            'id': 'a-1',
            'kind': 'unfamiliar',
            'title': 'Unfamiliar debit of GH₵ 320.00',
            'subtitle': 'QuickMart Online · Today, 09:15',
            'unread': true,
          },
        ],
      };
    }
    if (path == '/v1/disputes') return {'items': []};
    if (path == '/v1/banks') return _mockBanks;
    if (path == '/v1/networks') {
      return [
        {'id': 'n1', 'code': 'MTN', 'name': 'MTN', 'helper_text': null, 'sort_order': 1},
        {'id': 'n2', 'code': 'TELECEL', 'name': 'Telecel', 'helper_text': null, 'sort_order': 2},
        {'id': 'n3', 'code': 'AT', 'name': 'AT', 'helper_text': 'Formerly AirtelTigo', 'sort_order': 3},
      ];
    }
    if (path == '/v1/recipients') return {'items': []};
    return {};
  }
}

class _MockAuthController extends AuthController {
  _MockAuthController(this._themeMode);

  final ThemeMode _themeMode;

  @override
  AuthState build() {
    return AuthState(
      initialized: true,
      isAuthenticated: true,
      themeMode: _themeMode,
      reduceMotion: true,
      profile: CustomerProfile.fromJson({
        'id': 'u-alex',
        'full_name': 'Alex Mensah',
        'mobile_number': '0245550101',
        'region': 'Greater Accra',
        'preferences': {
          'theme': _themeMode == ThemeMode.dark ? 'dark' : 'light',
          'text_scale': '1',
          'reduce_transparency': false,
          'reduce_motion': true,
          'hide_balance_on_signin': false,
          'alerts_enabled': true,
        },
      }),
    );
  }
}

String _hexColor(Color c) {
  final argb = c.toARGB32();
  return '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
}

Future<void> _savePng(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String path,
) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = boundary.toImageSync(pixelRatio: 2.0);
  final byteData = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  final bytes = byteData!.buffer.asUint8List();
  await tester.runAsync(() async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  });
  image.dispose();
}

List<Map<String, dynamic>> _collectTextAndIconBoxes(BuildContext rootCtx) {
  final items = <Map<String, dynamic>>[];

  void visit(Element el) {
    final ro = el.renderObject;
    final w = el.widget;
    // Skip inactive IndexedStack / hidden Offstage subtrees completely.
    if (w is Offstage && w.offstage) return;
    if (ro is RenderBox && ro.hasSize && ro.attached && ro.size.width > 0 && ro.size.height > 0) {
      if (w is Icon) {
        final iconColor = w.color ?? IconTheme.of(el).color ?? Colors.black;
        final origin = ro.localToGlobal(Offset.zero);
        if (origin.dx >= 0 && origin.dy >= 0 && origin.dx < 390 && origin.dy < 844) {
          items.add({
            'label': 'Icon(${w.icon?.codePoint ?? 0})',
            'kind': 'icon',
            'color': _hexColor(iconColor),
            'font_size': w.size ?? 24.0,
            'is_bold': false,
            'rect': [origin.dx, origin.dy, ro.size.width, ro.size.height],
          });
        }
        return;
      }
      if (w is RichText) {
        final plain = w.text.toPlainText().trim();
        if (plain.isNotEmpty) {
          final style = w.text.style;
          final color = style?.color ?? DefaultTextStyle.of(el).style.color ?? Colors.black;
          final fontSize = style?.fontSize ?? DefaultTextStyle.of(el).style.fontSize ?? 14.0;
          final weight = style?.fontWeight ?? DefaultTextStyle.of(el).style.fontWeight ?? FontWeight.w400;
          final origin = ro.localToGlobal(Offset.zero);
          if (origin.dx >= 0 && origin.dy >= 0 && origin.dx < 390 && origin.dy < 844) {
            items.add({
              'label': plain,
              'kind': 'text',
              'color': _hexColor(color),
              'font_size': fontSize,
              'is_bold': weight.value >= 700,
              'rect': [origin.dx, origin.dy, ro.size.width, ro.size.height],
            });
          }
        }
        return;
      }
    }
    el.debugVisitOnstageChildren(visit);
  }

  rootCtx.visitChildElements(visit);
  return items;
}

void main() {
  testWidgets(
    'Capture after screenshots and contrast manifest',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repoRoot = Directory.current.parent.path;
      final screensDir = '$repoRoot/docs/screenshots';
      final tmpDir = '$repoRoot/app/build/contrast_tmp';
      await tester.runAsync(() async {
        await Directory(screensDir).create(recursive: true);
        await Directory(tmpDir).create(recursive: true);
      });

      final manifestScreens = <Map<String, dynamic>>[];

      Future<void> capture(
        String id,
        String themeName,
        Widget child,
      ) async {
        final isDark = themeName == 'dark';
        final baseTheme = isDark ? EmberTheme.dark() : EmberTheme.light();
        final boundaryKey = GlobalKey();
        final themeMode = isDark ? ThemeMode.dark : ThemeMode.light;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              apiClientProvider.overrideWithValue(_MockApi()),
              tokenStorageProvider.overrideWithValue(_MockStorage()),
              authControllerProvider.overrideWith(() => _MockAuthController(themeMode)),
            ],
            child: RepaintBoundary(
              key: boundaryKey,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: baseTheme,
                home: EmberBackdrop(
                  reduceMotion: true,
                  child: child,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final shotPath = '$screensDir/$id-$themeName-$_phase.png';
        await _savePng(tester, boundaryKey, shotPath);
        final items = _collectTextAndIconBoxes(boundaryKey.currentContext!);

        manifestScreens.add({
          'id': id,
          'theme': themeName,
          'dpr': 2.0,
          'screenshot': shotPath,
          'bg_image': shotPath,
          'items': items,
        });
      }

      await capture(
        'SPLASH-stage1',
        'light',
        const SplashScreen(debugStageProgress: 0.20, autoNavigate: false),
      );
      await capture(
        'SPLASH-stage2',
        'light',
        const SplashScreen(debugStageProgress: 0.56, autoNavigate: false),
      );
      await capture('LOGIN', 'light', const SignInScreen());
      await capture('HOME', 'light', const HomeShell());
      await capture('HOME', 'dark', const HomeShell());
      await capture('TRANSFERS', 'light', const TransfersTabScreen());
      await capture('HISTORY', 'light', const HistoryScreen());
      await capture('PROFILE', 'light', const SettingsScreen());
      await capture('CHOOSE-BANK', 'light', const ChooseBankScreen(banks: _mockBanks));
      await capture('GALLERY', 'light', const GlassComponentGallery());
      await capture('GALLERY', 'dark', const GlassComponentGallery());
      await capture(
        'RESULT',
        'light',
        Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EmberGlassSurface(
              level: GlassLevel.level2,
              borderRadius: 24,
              child: PaymentResultSheet(
                initialResult: const {
                  'transaction_id': 'tx-10',
                  'reference': 'NB-TXN-90001',
                  'kind': 'transfer',
                  'status': 'SUCCESSFUL',
                  'money_deducted': true,
                  'reversal_status': 'NONE',
                  'total_pesewas': 20100,
                },
              ),
            ),
          ),
        ),
      );
      await capture(
        'DIALOG',
        'light',
        Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: EmberGlassSurface(
                level: GlassLevel.level2,
                borderRadius: 24,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Cancel Transfer?',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'If you cancel now, this transfer draft will be discarded.',
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(onPressed: () {}, child: const Text('Keep going')),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: EmberColors.failedInk,
                            minimumSize: const Size(88, 44),
                          ),
                          onPressed: () {},
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await capture(
        'REVIEW',
        'light',
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 40),
                Text(
                  'Confirm Transfer with PIN',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 16),
                EmberGlassSurface(
                  level: GlassLevel.level3,
                  borderRadius: 18,
                  padding: EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Paying Kofi Boateng',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'GH₵ 201.00',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [Text('Amount'), Text('GH₵ 200.00')],
                        ),
                        SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [Text('Fee'), Text('GH₵ 1.00')],
                        ),
                        Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [Text('Total'), Text('GH₵ 201.00')],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final manifestPath = '$tmpDir/manifest-$_phase.json';
      await tester.runAsync(() async {
        await File(manifestPath).writeAsString(
          jsonEncode({'phase': _phase, 'screens': manifestScreens}),
        );
      });
    },
    skip: !_captureEnabled,
  );
}
