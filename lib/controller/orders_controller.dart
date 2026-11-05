import 'package:get/get.dart';
import 'package:flutter/material.dart'; // تمت الإضافة لدعم TextEditingController
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../views/banned_screen.dart';
import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
class OrdersController extends GetxController {
  StreamSubscription? banSubscription;
  RxBool isLoading = true.obs;
  
  String shopPhone = '';
  RxMap<String, dynamic> shopData = <String, dynamic>{}.obs; // 🌟 تحويلها لـ RxMap تفاعلية
  double? shopLat;
  double? shopLng;

  RxInt unreadNotifications = 0.obs;
  DateTime? lastSeenNotifications;
  String? targetAutoOpenPartId;
  String? targetAutoOpenToolId;
 
  @override
  void onInit() {
    super.onInit();
    _initializeData();
  }

  @override
  void onClose() {
    banSubscription?.cancel(); // 🌟 إغلاق الاستماع عند تسجيل الخروج
    super.onClose();
  }

 Future<void> _initializeData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String savedPhone = prefs.getString('shop_phone') ?? '';
      if (savedPhone.isNotEmpty) {
        shopPhone = savedPhone.replaceAll(RegExp(r'[^\d]'), '');
        if (shopPhone.startsWith('964')) shopPhone = '0${shopPhone.substring(3)}';
        if (shopPhone.startsWith('00964')) shopPhone = '0${shopPhone.substring(5)}';
      }

      // قراءة الكاش فوراً
      String? cached = prefs.getString('cached_shop_data');
      if (cached != null && cached.isNotEmpty && shopData.isEmpty) {
        try {
          shopData.assignAll(Map<String, dynamic>.from(jsonDecode(cached)));
          isLoading.value = false; // 🌟 فتح الواجهة فوراً بالكاش بدون انتظار
        } catch (_) {}
      }
      
      String? lastSeenStr = prefs.getString('last_seen_notifications');
      if (lastSeenStr != null) {
        lastSeenNotifications = DateTime.parse(lastSeenStr);
      }

      if (shopPhone.isNotEmpty) {
        await fetchShopData(); 
        listenToBanStatus(); 
        await saveDeviceToken();
      } else {
        isLoading.value = false;
      }
    } catch(e) {
      isLoading.value = false;
    }
  }

  Future<void> fetchShopData() async {
    try {
      var snapshot = await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: shopPhone).get();
      if (snapshot.docs.isNotEmpty) {
        shopData.assignAll(snapshot.docs.first.data());
        shopLat = shopData['latitude']?.toDouble();
        shopLng = shopData['longitude']?.toDouble();

        final prefs = await SharedPreferences.getInstance();
        Map<String, dynamic> cacheableMap = Map<String, dynamic>.from(shopData);
        cacheableMap.removeWhere((key, value) => value is Timestamp);
        await prefs.setString('cached_shop_data', jsonEncode(cacheableMap));
      }
    } catch (e) {
      // تجاهل الخطأ
    } finally {
      isLoading.value = false; 
    }
  }
  // دالة لتصفير الإشعارات وحفظ الوقت
  Future<void> markNotificationsAsSeen() async {
    unreadNotifications.value = 0;
    lastSeenNotifications = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_seen_notifications', lastSeenNotifications!.toIso8601String());
  }


 // تحديث حالة التوصيل للشركة فقط (فكرة عبقرية وسريعة جداً)
  
  

  
  void listenToBanStatus() {
    banSubscription = FirebaseFirestore.instance
        .collection('shops')
        .where('phone', isEqualTo: shopPhone)
        .snapshots()
        .listen((snapshot) async {
      if (snapshot.docs.isNotEmpty) {
        var doc = snapshot.docs.first;
        var currentData = doc.data();

        // 🌟 الحل السحري: تحديث بيانات المحل (بما فيها العمولة) لحظياً من الفايربيس
shopData.assignAll(currentData);       
        isLoading.value = true;
        isLoading.value = false;

        if (currentData['isBanned'] == true) {
          Timestamp? banUntilTs = currentData['banUntil'] as Timestamp?;
          
          if (banUntilTs != null && DateTime.now().isAfter(banUntilTs.toDate())) {
            await doc.reference.update({
              'isApproved': true, 'status': 'approved', 'isBanned': false,
              'banReason': FieldValue.delete(), 'banUntil': FieldValue.delete(),
            });
          } else {
            Get.offAll(() => BannedScreen(
              reason: currentData['banReason'] ?? 'مخالفة', 
              banUntil: banUntilTs?.toDate()
            ));
          }
        }
      }
    });
  }
 Future<void> saveDeviceToken() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;
    NotificationSettings settings = await messaging.requestPermission();
    
    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      String? token = await messaging.getToken();
      
      // الاشتراك بمجموعة الفنيين لاستلام الاستغاثة والطلبات الجديدة والتطبيق مغلق
      await messaging.subscribeToTopic('technicians'); 

      if (token != null && shopPhone.isNotEmpty) {
        await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: shopPhone).get().then((snapshot) {
          if(snapshot.docs.isNotEmpty) {
             snapshot.docs.first.reference.update({'fcmToken': token});
          }
        });
      }

      // ==========================================
      // إظهار الإشعار والتطبيق مفتوح بيد الفني
      // ==========================================
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        if (message.notification != null) {
          Get.snackbar(
            message.notification!.title ?? 'إشعار جديد',
            message.notification!.body ?? '',
            snackPosition: SnackPosition.TOP,
            backgroundColor: Colors.white.withOpacity(0.9),
            colorText: Colors.black87,
            icon: const Icon(Icons.notifications_active, color: Colors.blue, size: 30),
            duration: const Duration(seconds: 5),
            margin: const EdgeInsets.all(10),
            borderWidth: 1,
            borderColor: Colors.blue.shade200,
          );
        }
      });
      // ==========================================
    }
  }
 
}