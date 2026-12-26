import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'shop_account.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart'; // 👈 لإدارة التخزين (تسجيل الخروج)
import '../main.dart';
import '../widgets/retail_shop_session.dart';
import 'package:get/get.dart';
// في أعلى الملف (أضف الاستيرادين الجديدين تحت orders_controller):
import '../controller/orders_controller.dart';
import '../controller/trader_orders_controller.dart';

class ShopProfileScreen extends StatelessWidget {
  final Map<String, dynamic> shopData;
  const ShopProfileScreen({super.key, required this.shopData});
  // دالة مساعدة لفك تشفير وعرض الصور بأمان
  Widget _buildSafeImage(String imageString,
      {double width = double.infinity,
      double? height,
      BoxFit fit = BoxFit.cover}) {
    if (imageString.trim().isEmpty) {
      return Container(
          width: width,
          height: height,
          color: Colors.grey.shade300,
          child: const Icon(Icons.image_not_supported,
              color: Colors.grey, size: 50));
    }
    if (imageString.trim().startsWith('http')) {
      return Image.network(imageString.trim(),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => _errorImage(width, height));
    } else {
      try {
        String cleanBase64 =
            imageString.trim().replaceAll(RegExp(r'[^a-zA-Z0-9+/=]'), '');
        int pad = cleanBase64.length % 4;
        if (pad > 0) cleanBase64 += '=' * (4 - pad);
        return Image.memory(base64Decode(cleanBase64),
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, __, ___) => _errorImage(width, height));
      } catch (e) {
        return _errorImage(width, height);
      }
    }
  }

  Widget _errorImage(double width, double? height) {
    return Container(
        width: width,
        height: height ?? 100,
        color: Colors.grey.shade200,
        child: const Icon(Icons.broken_image, color: Colors.grey));
  }

  // دالة لعرض الصورة بكامل الشاشة عند الضغط عليها
  void _showFullScreenImage(BuildContext context, String imageString) {
    if (imageString.trim().isEmpty) return;
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              panEnabled: true,
              minScale: 1,
              maxScale: 4,
              child: _buildSafeImage(imageString,
                  fit: BoxFit.contain,
                  height: MediaQuery.of(context).size.height * 0.7),
            ),
            Positioned(
                top: 10,
                right: 10,
                child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.pop(dialogCtx)))),
          ],
        ),
      ),
    );
  }

  // دالة مساعدة لإنشاء كروت المعلومات أسفل الصفحة
  Future<void> _logout(BuildContext context) async {
    bool confirm = await showDialog(
          context: context,
          builder: (dialogContext) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  title: const Row(
                    children: [
                      Icon(Icons.logout, color: Colors.red),
                      SizedBox(width: 10),
                      Text("تسجيل الخروج",
                          style: TextStyle(
                              fontWeight: FontWeight.bold, color: Colors.red)),
                    ],
                  ),
                  content: const Text(
                      "هل أنت متأكد أنك تريد تسجيل الخروج من حسابك؟"),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text("إلغاء",
                            style: TextStyle(
                                color: Colors.grey,
                                fontWeight: FontWeight.bold))),
                    ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text("خروج",
                            style: TextStyle(color: Colors.white)))
                  ])),
        ) ??
        false;

    if (confirm && context.mounted) {
      final prefs = await SharedPreferences.getInstance();
      // 🌟 إضافة مسح fcmToken من قاعدة البيانات لإيقاف إشعارات الأشباح 🌟
      try {
        String? currentPhone =
            prefs.getString('shop_phone') ?? shopData['phone'];
        if (currentPhone != null && currentPhone.isNotEmpty) {
          var shopQuery = await FirebaseFirestore.instance
              .collection('shops')
              .where('phone', isEqualTo: currentPhone)
              .limit(1)
              .get();

          if (shopQuery.docs.isNotEmpty) {
            await shopQuery.docs.first.reference.update({
              'fcmToken': FieldValue.delete(),
            });
          }
        }
      } catch (e) {
        debugPrint("خطأ في مسح توكن الإشعارات: $e");
      }
      // 1. مسح رقم الهاتف والبيانات المؤقتة القديمة من الجهاز تماماً
      await FirebaseAuth.instance.signOut();
      await prefs.remove('shop_phone');
      await prefs.remove(RetailShopSession.loginUidKey);
      await prefs.remove('cached_shop_data');
      await prefs.remove('regionPrices');
      await prefs.remove('extraGovernorates');

      // 🌟 2. تدمير جميع الكلاسات من الذاكرة (RAM) بـ force: true لإنهاء حساب الشركة القديم تماماً
      Get.delete<OrdersController>(force: true);
      Get.delete<TraderOrdersController>(force: true);

      if (context.mounted) {
        Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const SplashScreen()),
            (route) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String value(String k) => (shopData[k] ?? '').toString().trim();
    final cover = value('shopImageUrl'), avatar = value('ownerImageUrl');
    final name = value('shopName'), phone = value('phone');
    final owner = value('technicianName').isEmpty
        ? value('ownerName')
        : value('technicianName');
    Widget info(String label, String v) => Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Text(label,
              style: const TextStyle(
                  color: Colors.black54, fontWeight: FontWeight.bold)),
          const SizedBox(width: 12),
          Expanded(
              child: Text(v.isEmpty ? '—' : v,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)))
        ]));
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
                backgroundColor: accountColor,
                foregroundColor: Colors.white,
                title: const Text('الملف الشخصي')),
            body: SafeArea(
                top: false,
                child: ListView(children: [
                  LayoutBuilder(builder: (context, c) {
                    final h = c.maxWidth.clamp(0, 650) * .51,
                        r = c.maxWidth.clamp(0, 460) * .135;
                    return Stack(children: [
                      Column(children: [
                        GestureDetector(
                            onTap: () => _showFullScreenImage(context, cover),
                            child: _buildSafeImage(cover, height: h)),
                        Container(
                            alignment: Alignment.centerRight,
                            constraints: BoxConstraints(minHeight: r * 1.4),
                            padding: EdgeInsets.only(
                                right: r * 2 + 30, left: 12, top: 6, bottom: 8),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name,
                                      style: const TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.bold)),
                                  Text(phone,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(fontSize: 19))
                                ]))
                      ]),
                      Positioned(
                          right: 16,
                          top: h - r * .75,
                          child: GestureDetector(
                              onTap: () =>
                                  _showFullScreenImage(context, avatar),
                              child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      boxShadow: [
                                        BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 7)
                                      ]),
                                  child: ClipOval(
                                      child: _buildSafeImage(avatar,
                                          width: 2 * r, height: 2 * r))))),
                    ]);
                  }),
                  Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                                decoration: BoxDecoration(
                                    border: Border.all(color: Colors.black26),
                                    borderRadius: BorderRadius.circular(15)),
                                child: Column(children: [
                                  info('صاحب المحل', owner),
                                  const Divider(height: 1),
                                  FutureBuilder<String>(
                                      future: resolveShopAddress(shopData),
                                      builder: (_, s) => info(
                                          'العنوان',
                                          s.data ??
                                              savedAddress(shopData) ??
                                              'جارٍ تحديد العنوان…'))
                                ])),
                            const SizedBox(height: 16),
                            AccountTile(
                                name: name,
                                phone: phone,
                                image: (v) => _buildSafeImage(v,
                                    width: 74,
                                    height: 90,
                                    fit: BoxFit.contain)),
                            const SizedBox(height: 18),
                            OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red.shade800,
                                    side: const BorderSide(color: Colors.red),
                                    padding: const EdgeInsets.all(14),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12))),
                                onPressed: () => _logout(context),
                                icon: const Icon(Icons.logout),
                                label: const Text('تسجيل الخروج',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17)))
                          ]))
                ]))));
  }
}

String? savedAddress(Map data) {
  String read(String key) => (data[key] ?? '').toString().trim();
  final parts = ['governorate', 'district', 'subDistrict']
      .map(read)
      .where((s) => s.isNotEmpty)
      .toSet();
  for (final k in ['address', 'shopAddress', 'area']) {
    final v = read(k);
    if (v.isNotEmpty &&
        !v.contains('تم التحديد عبر الخريطة') &&
        v != 'موقع غير محدد') {
      if (parts.isEmpty || parts.every((part) => v.contains(part))) return v;
      parts.add(v);
      break;
    }
  }
  return parts.isEmpty ? null : parts.join(' • ');
}

Future<String> resolveShopAddress(Map data) async {
  final saved = savedAddress(data);
  if (saved != null) return saved;
  final lat = double.tryParse('${data['latitude']}'),
      lng = double.tryParse('${data['longitude']}');
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180 ||
      (lat == 0 && lng == 0)) return 'العنوان غير مسجّل';
  try {
    final text =
        await const MethodChannel('appliances_store_app/product_photo_picker')
            .invokeMethod<String>('shopAddress', {
      'latitude': lat,
      'longitude': lng
    }).timeout(const Duration(seconds: 8));
    if (text != null && text.trim().isNotEmpty) return text;
  } catch (_) {}
  return '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}
