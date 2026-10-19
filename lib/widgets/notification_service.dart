import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../views/orders_screen.dart'; // تأكد من مسار الشاشة لديك
import '../controller/orders_controller.dart'; 
import '../controller/delivery_controller.dart'; // 🌟 إضافة
import '../controller/trader_orders_controller.dart'; // 🌟 إضافة

// 🌟 دالة الخلفية يجب أن تبقى خارج الكلاس لتعمل والتطبيق مغلق
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint("تم استقبال إشعار والتطبيق مغلق: ${message.messageId}");
}

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static Future<void> initialize() async {
    // 1. طلب الصلاحيات
    NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      debugPrint('تم إعطاء صلاحية الإشعارات');
    }

    // 2. تفعيل الاستماع للإشعارات في الخلفية
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // 3. الاستماع للإشعارات والتطبيق مفتوح (المقدمة)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification != null) {
        Get.snackbar(
          message.notification!.title ?? 'إشعار جديد',
          message.notification!.body ?? '',
          backgroundColor: Colors.green,
          colorText: Colors.white,
          snackPosition: SnackPosition.TOP,
          duration: const Duration(seconds: 4),
          icon: const Icon(Icons.notifications_active, color: Colors.white),
          onTap: (snack) {
            _handleNotificationClick(message.data);
          },
        );
      }
    });

    // 4. فتح التطبيق عبر الضغط على الإشعار (إذا كان التطبيق في الخلفية)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleNotificationClick(message.data);
    });

    // 🌟 التعديل الأهم: فتح التطبيق من الإشعار إذا كان التطبيق مغلقاً تماماً (Terminated)
    RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      // تأخير بسيط لضمان بناء التطبيق وتحميل GetX قبل قراءة الإشعار
      Future.delayed(const Duration(milliseconds: 800), () {
        _handleNotificationClick(initialMessage.data);
      });
    }

    // 5. حفظ التوكن
    await saveDeviceToken();
  }

 // 🌟 الدالة الذكية المحدثة (بدون تدمير الكنترولرات للحفاظ على استقرار الواجهة) 🌟
  static void _handleNotificationClick(Map<String, dynamic> data) {
    if (Get.isSnackbarOpen) {
      Get.closeCurrentSnackbar();
    }

    if (data.isNotEmpty) {
      String type = data['type'] ?? '';
      
      if (type == 'stock_empty') {
        String targetId = data['targetId'] ?? '';
        int tabIndex = int.tryParse(data['tabIndex']?.toString() ?? '0') ?? 0;
        
        if (targetId.isNotEmpty) {
          final ordersCtrl = Get.isRegistered<OrdersController>() 
              ? Get.find<OrdersController>() 
              : Get.put(OrdersController(), permanent: true);

          if (tabIndex == 0) {
            ordersCtrl.targetAutoOpenPartId = targetId; 
          } else if (tabIndex == 1) {
            ordersCtrl.targetAutoOpenToolId = targetId; 
          }

          Future.delayed(const Duration(milliseconds: 150), () {
            // 🌟 استبدال Get.to بـ Get.offAll لمنع تراكم الشاشات
            Get.offAll(() => OrdersScreen(initialTab: tabIndex));
          });
          return; 
        }
      }
      
      if (type == 'new_company_order') {
        Future.delayed(const Duration(milliseconds: 150), () {
          // 🌟 استبدال Get.to بـ Get.offAll 
          Get.offAll(() => const OrdersScreen(initialTab: 2));
        });
        return;
      }
    }
    
    // التوجيه الافتراضي
    // 🌟 استبدال Get.to بـ Get.offAll 
    Get.offAll(() => const OrdersScreen());
  }
  static Future<void> saveDeviceToken() async {
    final prefs = await SharedPreferences.getInstance();
    String? currentPhone = prefs.getString('shop_phone');
    
    if (currentPhone == null) return;

    String cleanPhone = currentPhone.replaceAll(RegExp(r'[^\d]'), '');
    if(cleanPhone.startsWith('964')) cleanPhone = '0${cleanPhone.substring(3)}';
    if(cleanPhone.startsWith('00964')) cleanPhone = '0${cleanPhone.substring(5)}';

    String? token = await _messaging.getToken();
    
    if (token != null) {
      var snap = await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: cleanPhone).limit(1).get();
      if (snap.docs.isNotEmpty) {
        await snap.docs.first.reference.update({
          'fcmToken': token,
        });
        debugPrint("تم حفظ التوكن بنجاح");
      }
    }
  }
}