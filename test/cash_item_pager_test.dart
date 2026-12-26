import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appliances_store_app/widgets/cash_item_pager.dart';

void main() {
  testWidgets('Arabic swipe, advance on confirmation, skip resolved and wrap',
      (tester) async {
    Future<void> show(Set<String> pending) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                      width: 350,
                      child: CashItemPager(
                          ids: const ['a:0', 'a:1', 'b:0'],
                          pending: pending,
                          builder: (_, i) => Text('item $i')))))));
      await tester.pumpAndSettle();
    }

    await show({'a:0', 'a:1', 'b:0'});
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await show({'a:0', 'a:1', 'b:0'});
    expect(find.text('2 / 3'), findsOneWidget);
    await show({'a:0', 'b:0'});
    expect(find.text('3 / 3'), findsOneWidget);
    await show({'a:0'});
    expect(find.text('1 / 3'), findsOneWidget);
    await show({});
    expect(tester.takeException(), isNull);
  });
}
