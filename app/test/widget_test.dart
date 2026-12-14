import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_bank/app.dart';

void main() {
  testWidgets('NovaBankApp renders root shell cleanly', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: NovaBankApp()));
    await tester.pumpAndSettle();

    expect(find.text('Nova Bank'), findsOneWidget);
  });
}
