import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appliances_store_app/widgets/cash_product.dart';

void main() {
  testWidgets('cash item gallery arrows, fullscreen swipe and single image',
      (t) async {
    Future<void> show(List<String> photos,
        {String details = 'ضمان سنة'}) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                      width: 282,
                      child: CashProduct(
                          key: ValueKey(photos.length),
                          item: {
                            'name': 'غسالة',
                            'imageUrls': photos,
                            'details': details
                          },
                          price: '500,000 د.ع',
                          photo: (s) => Center(child: Text(s))))))));
      await t.pumpAndSettle();
    }

    await show(['one', 'two']);
    expect(find.text('ضمان سنة'), findsOneWidget);
    for (final tip in ['الصورة التالية', 'الصورة السابقة']) {
      expect(t.getCenter(find.byTooltip(tip)).dy,
          t.getCenter(find.text('one')).dy);
    }
    await t.tap(find.byTooltip('الصورة التالية'));
    await t.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);
    await t.tap(find.text('two'));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-650, 0));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('إغلاق الصور'));
    await t.pumpAndSettle();
    expect(find.text('one'), findsOneWidget);
    const long = 'أول\nثاني\nثالث\nرابع';
    await show(['one'], details: long);
    final text = find.text(long);
    final scroll =
        find.ancestor(of: text, matching: find.byType(SingleChildScrollView));
    expect(t.getSize(scroll).height, closeTo(36.4, 0.1));
    final start = t.getTopLeft(text).dy;
    await t.drag(scroll, const Offset(0, -55));
    await t.pumpAndSettle();
    expect(t.getTopLeft(text).dy, lessThan(start));
    await t.drag(scroll, const Offset(0, 55));
    await t.pumpAndSettle();
    expect(t.getTopLeft(text).dy, closeTo(start, 0.1));
    expect(find.byTooltip('الصورة التالية'), findsNothing);
  });
}
