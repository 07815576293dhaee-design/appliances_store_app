import 'package:get/get.dart';
import 'package:flutter/material.dart'; // تمت الإضافة لدعم TextEditingController
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../views/banned_screen.dart';
import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';
import 'delivery_controller.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
class OrdersController extends GetxController {
  StreamSubscription? banSubscription;
  RxBool isLoading = true.obs;
  RxBool isDeliveryAvailable = false.obs;
  RxDouble deliveryRadius = 5.0.obs;

  String shopPhone = '';
  Map<String, dynamic> shopData = {};
  double? shopLat;
  double? shopLng;

RxInt unreadNotifications = 0.obs;
  DateTime? lastSeenNotifications;
  String? targetAutoOpenPartId; // 🌟 حصري لقسم العروض (قطع الغيار)
  String? targetAutoOpenToolId; // 🌟 حصري لقسم الأدوات
 
  @override
  void onInit() {
    super.onInit();
    _initializeData();
  }

  @override
  void onClose() {
   
    super.onClose();
  }

 Future<void> _initializeData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      shopPhone = prefs.getString('shop_phone') ?? '';
      
      // جلب تاريخ آخر مشاهدة للإشعارات
      String? lastSeenStr = prefs.getString('last_seen_notifications');
      if (lastSeenStr != null) {
        lastSeenNotifications = DateTime.parse(lastSeenStr);
      }

      if (shopPhone.isNotEmpty) {
        // 🌟 تعديل جوهري: ننتظر جلب البيانات من السيرفر (Firebase) أولاً لضمان وجود حقل merchantType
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
        shopData = snapshot.docs.first.data();
        shopLat = shopData['latitude']?.toDouble();
        shopLng = shopData['longitude']?.toDouble();
        isDeliveryAvailable.value = shopData['isDeliveryAvailable'] ?? false;
        deliveryRadius.value = shopData['deliveryRadius']?.toDouble() ?? 5.0;
        
      
       // 🌟 استرجاع أسعار ومناطق التوصيل من السيرفر بعد مسح التطبيق 🌟
        final deliveryCtrl = Get.put(DeliveryController());
        
        if (shopData['regionPrices'] != null) {
          Map<String, dynamic> dbPrices = shopData['regionPrices'];
          deliveryCtrl.regionPrices.assignAll(dbPrices.map((key, value) => MapEntry(key, (value as num).toDouble())));
        }
        
        if (shopData['extraGovernorates'] != null) {
          List<dynamic> dbGovs = shopData['extraGovernorates'];
          deliveryCtrl.extraGovernorates.assignAll(dbGovs.map((e) => e.toString()).toList());
        }
        
        // حفظها محلياً لكي لا يحتاج لسحبها مرة أخرى
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('regionPrices', json.encode(deliveryCtrl.regionPrices));
        await prefs.setStringList('extraGovernorates', deliveryCtrl.extraGovernorates.toList());
        // 🌟 نهاية الإضافة 🌟

        // حفظ البيانات محلياً للمرة القادمة
        await prefs.setString('cached_shop_data', jsonEncode(shopData));
      }
    } catch (e) {
      // تجاهل الخطأ لكي لا يتعطل التطبيق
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
  void toggleDelivery(bool value) {
    isDeliveryAvailable.value = value;
    if (value) deliveryRadius.value = 5.0; 
    
    String currentPhone = shopData['phone'] ?? shopPhone;

    if (currentPhone.isNotEmpty) {
      // تحديث ملف الشركة فقط بجزء من الثانية
      FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: currentPhone).get().then((snapshot) {
        if(snapshot.docs.isNotEmpty) {
           snapshot.docs.first.reference.update({
              'isDeliveryAvailable': value,
              'deliveryRadius': deliveryRadius.value,
           });
        }
      });
    }
  }
  void updateDeliveryRadius(double radius) {
    deliveryRadius.value = radius; // تحديث القيمة في الواجهة مباشرة عبر GetX
    
    // حفظ الرقم الجديد في فايرستور لكي يتعرف عليه تطبيق الزبون (فوني)
    if (shopPhone.isNotEmpty) {
      FirebaseFirestore.instance
          .collection('shops')
          .where('phone', isEqualTo: shopPhone)
          .get()
          .then((snapshot) {
        if(snapshot.docs.isNotEmpty) {
           snapshot.docs.first.reference.update({
              'deliveryRadius': radius,
           });
        }
      });
    }
  }

  double calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double R = 6371; 
    double dLat = (lat2 - lat1) * (math.pi / 180);
    double dLon = (lon2 - lon1) * (math.pi / 180);
    double a = math.sin(dLat / 2) * math.sin(dLat / 2) + 
               math.cos(lat1 * (math.pi / 180)) * math.cos(lat2 * (math.pi / 180)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c; 
  }

 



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
        shopData = currentData;
       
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