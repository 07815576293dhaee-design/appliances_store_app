import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/retail_shop_session.dart';

Query<Map<String, dynamic>> marketOrdersForShop(RetailShopSession merchant) {
  return FirebaseFirestore.instance.collection('market_orders').where(
        'shopId', whereIn: merchant.orderShopIds.toList(),
      );
}

class TraderOrdersController extends GetxController {
  final incomingOrders = <QueryDocumentSnapshot<Map<String, dynamic>>>[].obs;
  final isCheckingSession = true.obs;
  final isVerified = false.obs;
  final isLoading = false.obs;
  final ordersFailed = false.obs;

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _ordersSubscription;
  RetailShopSession? _merchant;
  int _generation = 0;

  User? get verifiedMerchant => shopSession?.user;

  RetailShopSession? get shopSession {
    final merchant = _merchant;
    return merchant?.user.uid == FirebaseAuth.instance.currentUser?.uid ? merchant : null;
  }

  @override
  void onInit() {
    super.onInit();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
          (_) => listenToIncomingOrders(),
        );
  }

  @override
  void onClose() {
    _generation++;
    _authSubscription?.cancel();
    _ordersSubscription?.cancel();
    super.onClose();
  }

  int get preparationOrdersCount => incomingOrders.where((doc) {
        final status = doc.data()['status'] ?? 'pending';
        return status == 'pending' || status == 'accepted';
      }).map((doc) {
        final batch = doc.data()['fulfillmentBatchId'];
        return batch is String && batch.isNotEmpty ? 'batch:$batch' : 'order:${doc.id}';
      }).toSet().length;

  Future<void> listenToIncomingOrders() async {
    final generation = ++_generation;
    final previous = _ordersSubscription;
    _ordersSubscription = null;
    isCheckingSession.value = true;
    isVerified.value = false;
    isLoading.value = false;
    ordersFailed.value = false;
    incomingOrders.clear();
    _merchant = null;

    try {
      await previous?.cancel();
      final prefs = await SharedPreferences.getInstance();
      if (isClosed || generation != _generation) return;
      final phone = prefs.getString('shop_phone');
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && phone != null) {
        final access = await shopApplication(user).get(const GetOptions(source: Source.server));
        if (isClosed || generation != _generation ||
            FirebaseAuth.instance.currentUser?.uid != user.uid) {
          return;
        }
        _merchant = RetailShopSession.from(user, phone, access.data());
      }
    } catch (error) {
      if (generation != _generation) return;
      debugPrint('تعذّر تحميل جلسة المحل: $error');
      ordersFailed.value = true;
      isCheckingSession.value = false;
      return;
    }
    final merchant = shopSession;
    isCheckingSession.value = false;
    if (merchant == null) return;

    isVerified.value = true;
    isLoading.value = true;
    _ordersSubscription = marketOrdersForShop(merchant).snapshots().listen(
      (snapshot) {
        if (generation != _generation ||
            verifiedMerchant?.uid != merchant.user.uid) {
          return;
        }
        if (!isLoading.value &&
            snapshot.docChanges.any(
              (change) => change.type == DocumentChangeType.added,
            )) {
          Get.snackbar(
            'طلب زبون جديد!',
            'تم استلام طلب شراء جديد.',
            backgroundColor: Colors.green,
            colorText: Colors.white,
            snackPosition: SnackPosition.TOP,
            icon: const Icon(Icons.shopping_bag, color: Colors.white),
          );
        }
        final orders = snapshot.docs.toList()
          ..sort((a, b) {
            final first = a.data()['createdAt'];
            final second = b.data()['createdAt'];
            if (first is! Timestamp) return second is Timestamp ? 1 : 0;
            if (second is! Timestamp) return -1;
            return second.compareTo(first);
          });
        incomingOrders.assignAll(orders);
        isLoading.value = false;
      },
      onError: (Object error) {
        if (generation != _generation) return;
        incomingOrders.clear();
        ordersFailed.value = true;
        isLoading.value = false;
        debugPrint('خطأ في جلب الطلبات: $error');
      },
    );
  }

  Future<void> updateOrderStatus(
      Iterable<String> orderIds, String status) async {
    if (verifiedMerchant == null) {
      throw StateError('سجّل الدخول إلى حساب المحل المعتمد.');
    }
    final db = FirebaseFirestore.instance;
    final batch = db.batch();
    for (final id in orderIds.toSet()) {
      batch.update(db.collection('market_orders').doc(id), {
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
        if (status == 'rejected') 'rejectedAt': FieldValue.serverTimestamp(),
        if (status == 'delivered') 'deliveredAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
}
