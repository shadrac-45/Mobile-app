import 'dart:ui' show SemanticsAction;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';
import 'package:ember_bank/core/widgets/ember_floating_dock.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';
import 'package:ember_bank/features/home/home_shell.dart';

class _FakeStorage extends TokenStorage {}

class _FakeApi extends ApiClient {
  _FakeApi() : super(storage: _FakeStorage());

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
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
            'subtitle': 'QuickMart Online',
            'unread': true,
          },
        ],
      };
    }
    return {'items': []};
  }
}

class _FakeAuth extends AuthController {
  _FakeAuth({
    this.reduceTransparency = false,
    this.reduceMotion = false,
  });

  final bool reduceTransparency;
  final bool reduceMotion;

  @override
  AuthState build() => AuthState(
        initialized: true,
        isAuthenticated: true,
        reduceTransparency: reduceTransparency,
        reduceMotion: reduceMotion,
        profile: CustomerProfile.fromJson({
          'id': 'u-1',
          'full_name': 'Alex Mensah',
          'mobile_number': '0245550101',
          'region': 'Greater Accra',
          'preferences': {
            'theme': 'light',
            'text_scale': '1',
            'reduce_transparency': reduceTransparency,
            'reduce_motion': reduceMotion,
            'hide_balance_on_signin': false,
            'alerts_enabled': true,
          },
        }),
      );
}

Widget _wrapHome({
  bool reduceTransparency = false,
  bool reduceMotion = false,
  bool highContrast = false,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(_FakeApi()),
      tokenStorageProvider.overrideWithValue(_FakeStorage()),
      authControllerProvider.overrideWith(
        () => _FakeAuth(
          reduceTransparency: reduceTransparency,
          reduceMotion: reduceMotion,
        ),
      ),
    ],
    child: MaterialApp(
      theme: EmberTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          highContrast: highContrast,
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: EmberBackdrop(
          reduceTransparency: reduceTransparency,
          reduceMotion: reduceMotion,
          child: const HomeShell(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('VIS-04/05/06: HomeShell uses EmberFloatingDock (not NavigationBar), >=48x44 tabs, semantics', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_wrapHome(reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Must not use Flutter's default NavigationBar or BottomNavigationBar.
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byType(EmberFloatingDock), findsOneWidget);

    // Every tab meets >= 48 high and >= 44 wide.
    for (final key in ['home', 'transfers', 'history', 'profile']) {
      final box = tester.getSize(find.byKey(ValueKey('dock-tab-$key')));
      expect(box.height >= 48, isTrue, reason: '$key height ${box.height} < 48');
      expect(box.width >= 44, isTrue, reason: '$key width ${box.width} < 44');
    }

    // Screen reader labels include tab N of 4 and selection state.
    expect(find.bySemanticsLabel('Home, tab 1 of 4, selected'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Transfers, tab 2 of 4, not selected'),
      findsOneWidget,
    );

    // Tapping Transfers updates selection semantics.
    await tester.tap(find.byKey(const ValueKey('dock-tab-transfers')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.bySemanticsLabel('Transfers, tab 2 of 4, selected'),
      findsOneWidget,
    );
  });

  testWidgets('VIS-08: <= 4 live BackdropFilter blurs on Home, all glass wrapped in RepaintBoundary, no blur in ListTile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_wrapHome(reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final blurCount = find.byType(BackdropFilter).evaluate().length;
    expect(blurCount, lessThanOrEqualTo(4));
    expect(blurCount, greaterThan(0));

    // Every EmberGlassSurface wraps a RepaintBoundary directly.
    for (final element in find.byType(EmberGlassSurface).evaluate()) {
      expect(
        find.descendant(
          of: find.byWidget(element.widget),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
    }

    // Zero BackdropFilter inside any ListTile row.
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  });

  testWidgets('VIS-07/UX-13: Reduce transparency (in-app and OS) disables all BackdropFilter blurs', (tester) async {
    await tester.pumpWidget(_wrapHome(reduceTransparency: true, reduceMotion: true));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);

    await tester.pumpWidget(_wrapHome(highContrast: true, reduceMotion: true));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('VIS-07/UX-13: Reduce motion (in-app and OS) sets dock pill duration to zero', (tester) async {
    await tester.pumpWidget(_wrapHome(reduceMotion: true));
    await tester.pump();
    final pillInApp = tester.widget<AnimatedAlign>(
      find.byKey(const ValueKey('dock-active-pill')),
    );
    expect(pillInApp.duration, Duration.zero);

    await tester.pumpWidget(_wrapHome(disableAnimations: true));
    await tester.pump();
    final pillOs = tester.widget<AnimatedAlign>(
      find.byKey(const ValueKey('dock-active-pill')),
    );
    expect(pillOs.duration, Duration.zero);
  });

  testWidgets('UX-03: Dock and Home render cleanly at 130% text scale without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_wrapHome(reduceMotion: true, textScale: 1.3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
  });

  testWidgets('UX-02/F2 & 360dp: Dock tabs expose SemanticsAction.tap and Home fits 360x802 without overflow', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 802);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_wrapHome(reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);

    final transfersNode = tester.getSemantics(
      find.bySemanticsLabel('Transfers, tab 2 of 4, not selected'),
    );
    expect(
      transfersNode.getSemanticsData().hasAction(SemanticsAction.tap),
      isTrue,
      reason: 'Dock tab must expose SemanticsAction.tap for TalkBack / Switch Access',
    );
    handle.dispose();
  });
}
