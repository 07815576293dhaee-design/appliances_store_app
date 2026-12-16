import 'package:appliances_store_app/widgets/shop_phone_verification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shop OTP uses the same canonical phone for saved and entered values',
      () {
    expect(internationalShopPhone('07705550000'), '+9647705550000');
    expect(internationalShopPhone('+964 770 555 0000'), '+9647705550000');
    expect(internationalShopPhone('٠٠٩٦٤٧٧٠٥٥٥٠٠٠٠'), '+9647705550000');
    expect(internationalShopPhone('0770555'), isNull);
  });
}
