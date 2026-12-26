import 'package:flutter/material.dart';
import 'package:appliances_store_app/views/shop_profile_screen.dart';
import 'package:appliances_store_app/views/shop_account.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registered area and map-only profiles', () async {
    expect(await resolveShopAddress({'area': 'الحيرة'}), 'الحيرة');
    expect(
        await resolveShopAddress({
          'area': 'تم التحديد عبر الخريطة',
          'latitude': 32.0,
          'longitude': 44.0
        }),
        '32.00000, 44.00000');
    expect(await resolveShopAddress({}), 'العنوان غير مسجّل');
  });
  testWidgets('shop profile fits narrow screen and replaces invoice',
      (tester) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(
        home: ShopProfileScreen(shopData: {
      'shopName': 'محل محمد',
      'technicianName': 'محمد علي',
      'phone': '07700000001',
      'governorate': 'النجف',
      'district': 'المناذرة',
      'subDistrict': 'الحيرة'
    })));
    await tester.pumpAndSettle();
    expect(find.text('مستحقاتي والمسترجعات'), findsOneWidget);
    expect(find.text('النجف • المناذرة • الحيرة'), findsOneWidget);
    expect(find.text('إجمالي الديون'), findsNothing);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('only net sales contribute to the profile', () {
    expect(
        money(total({
          'sales': [
            {'net': 285000},
            {'net': 190000}
          ],
          'returns': [
            {'net': 100}
          ]
        })),
        '475,000 د.ع');
    expect(total({'sales': []}), 0);
  });
}
