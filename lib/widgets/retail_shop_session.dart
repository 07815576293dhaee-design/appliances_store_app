import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'shop_phone_verification.dart';

DocumentReference<Map<String, dynamic>> shopApplication(User user) =>
    FirebaseFirestore.instance.collection('retail_shop_access').doc(user.uid);

DocumentReference<Map<String, dynamic>> shopApplicationNotification(User user) =>
    FirebaseFirestore.instance
        .collection('admin_notifications')
        .doc('retail_shop_application_${user.uid}');

Future<User> shopDeviceUser() async {
  final auth = FirebaseAuth.instance;
  final restored = auth.currentUser ?? await auth.authStateChanges().first;
  return restored ?? (await auth.signInAnonymously()).user!;
}

class RetailShopSession {
  static const loginUidKey = 'retail_shop_login_uid';

  const RetailShopSession(this.user, this.phone, {this.shopId});

  final User user;
  final String phone;
  final String? shopId;

  Set<String> get orderShopIds => {
        user.uid,
        phone,
        '+964${phone.substring(1)}',
        if (shopId != null) shopId!,
      };

  static RetailShopSession? from(
    User user,
    String phone,
    Map<String, dynamic>? application,
  ) {
    if (application?['status'] == 'approved' &&
        application?['phone'] == phone &&
        application?['shopId'] is String &&
        (application!['shopId'] as String).isNotEmpty) {
      return RetailShopSession(user, phone,
          shopId: application['shopId'] as String);
    }
    final international = internationalShopPhone(phone);
    if (international != null && user.phoneNumber == international) {
      return RetailShopSession(user, phone);
    }
    return null;
  }
}
