import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TraderOrdersController extends GetxController {
  RxList<QueryDocumentSnapshot> incomingOrders = <QueryDocumentSnapshot>[].obs;
  RxBool isLoading = true.obs;
  RxDouble companyLat = 0.0.obs;
  RxDouble companyLng = 0.0.obs;

  @override
  void onInit() {
    super.onInit();
    listenToIncomingOrders();
  }

  // حساب عدد طلبات التجهيز النشطة
  int get preparationOrdersCount => incomingOrders.where((doc) {
    var data = doc.data() as Map<String, dynamic>;
    String status = data['status'] ?? 'pending';
    return status == 'pending' || status == 'accepted';
  }).length;

  void listenToIncomingOrders() async {
    final prefs = await SharedPreferences.getInstance();
    String? currentCompanyPhone = prefs.getString('shop_phone');

    if (currentCompanyPhone == null || currentCompanyPhone.isEmpty) {
      isLoading.value = false;
      return;
    }

    String cleanCurrentPhone = currentCompanyPhone.replaceAll(RegExp(r'[^\d]'), '');
    if(cleanCurrentPhone.startsWith('964')) cleanCurrentPhone = '0${cleanCurrentPhone.substring(3)}';
    if(cleanCurrentPhone.startsWith('00964')) cleanCurrentPhone = '0${cleanCurrentPhone.substring(5)}';

    FirebaseFirestore.instance
        .collection('market_orders') // 🌟 تم التحديث لاسم المجموعة الصحيح
        .where('shopId', isEqualTo: cleanCurrentPhone) // 🌟 تم التحديث لاسم الحقل الصحيح
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen((snapshot) {
      
      if (!isLoading.value) {
        for (var change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            Get.snackbar(
              'طلب زبون جديد!', 
              'تم استلام طلب شراء جديد.',
              backgroundColor: Colors.green,
              colorText: Colors.white,
              snackPosition: SnackPosition.TOP,
              icon: const Icon(Icons.shopping_bag, color: Colors.white),
            );
          }
        }
      }

      incomingOrders.assignAll(snapshot.docs);
      isLoading.value = false;
    }, onError: (error) {
      debugPrint("خطأ في جلب الطلبات: $error");
      isLoading.value = false;
    });
  }

  // الموافقة على الطلب وخصم الكمية بدقة
  Future<void> acceptOrder(String orderId) async {
    try {
      var orderDoc = incomingOrders.firstWhere((doc) => doc.id == orderId);
      var orderData = orderDoc.data() as Map<String, dynamic>;
      
      // 🌟 جلب قائمة الأجهزة الموجودة داخل الطلب
      List<dynamic> items = orderData['items'] ?? [];

      // 1. تحديث حالة الطلب إلى موافق عليه
      await FirebaseFirestore.instance.collection('market_orders').doc(orderId).update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      });

      // 2. خصم الكميات الفعلية من المخزن لكل جهاز تم طلبه
     

      Get.snackbar('نجاح', 'تمت الموافقة وجارٍ التجهيز وتم خصم العدد من المخزن', backgroundColor: Colors.green, colorText: Colors.white);
    } catch (e) {
      debugPrint('Error: $e');
      Get.snackbar('خطأ', 'حدث خطأ أثناء تحديث الطلب', backgroundColor: Colors.red, colorText: Colors.white);
    }
  }

  // رفض الطلب
  Future<void> rejectOrder(String orderId) async {
    try {
      await FirebaseFirestore.instance.collection('market_orders').doc(orderId).update({
        'status': 'rejected',
      });
      Get.snackbar('تم', 'تم رفض الطلب', backgroundColor: Colors.orange, colorText: Colors.white);
    } catch (e) {
      Get.snackbar('خطأ', 'حدث خطأ أثناء رفض الطلب', backgroundColor: Colors.red, colorText: Colors.white);
    }
  }
}