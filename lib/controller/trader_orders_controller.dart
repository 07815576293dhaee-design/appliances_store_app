import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async'; // 🌟 تمت الإضافة لدعم StreamSubscription

class TraderOrdersController extends GetxController {
  RxList<QueryDocumentSnapshot> incomingOrders = <QueryDocumentSnapshot>[].obs;
  RxBool isLoading = true.obs;
  RxDouble companyLat = 0.0.obs;
  RxDouble companyLng = 0.0.obs;
  StreamSubscription<QuerySnapshot>? _ordersSubscription; // 🌟 التحكم بالاستماع

  @override
  void onInit() {
    super.onInit();
    listenToIncomingOrders();
  }

  @override
  void onClose() {
    _ordersSubscription?.cancel(); // 🌟 إيقاف الاستماع للحساب القديم فوراً عند حذفه
    super.onClose();
  }

  int get preparationOrdersCount => incomingOrders.where((doc) {
    var data = doc.data() as Map<String, dynamic>;
    String status = data['status'] ?? 'pending';
    return status == 'pending' || status == 'accepted';
  }).length;

 void listenToIncomingOrders({String? forcePhone}) async {
    isLoading.value = true;
    await _ordersSubscription?.cancel();
    incomingOrders.clear();

    String? currentCompanyPhone = forcePhone;
    if (currentCompanyPhone == null || currentCompanyPhone.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      currentCompanyPhone = prefs.getString('shop_phone');
    }

    if (currentCompanyPhone == null || currentCompanyPhone.isEmpty) {
      isLoading.value = false;
      return;
    }

    String cleanCurrentPhone = currentCompanyPhone.replaceAll(RegExp(r'[^\d]'), '');
    if (cleanCurrentPhone.startsWith('964')) cleanCurrentPhone = '0${cleanCurrentPhone.substring(3)}';
    if (cleanCurrentPhone.startsWith('00964')) cleanCurrentPhone = '0${cleanCurrentPhone.substring(5)}';

    // 🌟 إزالة orderBy من استعلام الفايربيس المباشر لمنع توقف الاستماع بسبب Firebase Index، وترتيبها برمجياً
    _ordersSubscription = FirebaseFirestore.instance
        .collection('market_orders')
        .where('shopId', isEqualTo: cleanCurrentPhone)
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

      // 🌟 ترتيب الطلبات من الأحدث للأقدم برمجياً وبأمان تام
      var sortedDocs = snapshot.docs.toList();
      sortedDocs.sort((a, b) {
        var dataA = a.data() as Map<String, dynamic>;
        var dataB = b.data() as Map<String, dynamic>;
        Timestamp? tA = dataA['createdAt'] as Timestamp?;
        Timestamp? tB = dataB['createdAt'] as Timestamp?;
        if (tA == null && tB == null) return 0;
        if (tA == null) return 1;
        if (tB == null) return -1;
        return tB.compareTo(tA);
      });

      incomingOrders.assignAll(sortedDocs);
      isLoading.value = false;
    }, onError: (error) {
      debugPrint("خطأ في جلب الطلبات: $error");
      isLoading.value = false;
    });
  }
  Future<void> acceptOrder(String orderId) async {
    try {
      await FirebaseFirestore.instance.collection('market_orders').doc(orderId).update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      });

      Get.snackbar('نجاح', 'تمت الموافقة وجارٍ التجهيز وتم خصم العدد من المخزن', backgroundColor: Colors.green, colorText: Colors.white);
    } catch (e) {
      debugPrint('Error: $e');
      Get.snackbar('خطأ', 'حدث خطأ أثناء تحديث الطلب', backgroundColor: Colors.red, colorText: Colors.white);
    }
  }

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