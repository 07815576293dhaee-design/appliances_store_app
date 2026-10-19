import 'package:appliances_store_app/widgets/installment_schedule_screen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../controller/orders_controller.dart';
import '../controller/trader_orders_controller.dart';
import '../views/orders_screen.dart'; 
import '../controller/delivery_controller.dart';

void showTraderNotificationsBottomSheet({
  required BuildContext context,
  required int unreadCompanyNotifsCount,
  required List<Map<String, dynamic>> latestCompanyNotifs,
  required VoidCallback onSeen,
}) {
  int initialIndex = (unreadCompanyNotifsCount > 0) ? 2 : 0; 
 Get.find<OrdersController>().markNotificationsAsSeen();
  
  // 🌟 التعديل الحاسم: حماية الكنترولر من الحذف العشوائي عند الانتقال
  final traderCtrl = Get.put(TraderOrdersController(), permanent: true);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder( 
      builder: (sheetContext, setSheetState) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            margin: const EdgeInsets.only(bottom: 40),
            height: MediaQuery.of(context).size.height * 0.75, 
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
            child: DefaultTabController(
              length: 3, 
              initialIndex: initialIndex,
              child: Builder(
                builder: (tabContext) {
                  final tabController = DefaultTabController.of(tabContext);
                  void checkAndClear() {
                    bool changed = false;
                    if ((tabController.index == 1 || tabController.index == 2) && unreadCompanyNotifsCount > 0) { 
                      unreadCompanyNotifsCount = 0; 
                      changed = true; 
                    }
                    if (changed) {
                      onSeen(); 
                      setSheetState(() {});
                    }
                  }
                  
                  tabController.removeListener(checkAndClear);
                  tabController.addListener(checkAndClear);
                  Future.microtask(() => checkAndClear());

                  var overdueNotifs = latestCompanyNotifs.where((n) => n['type'] == 'overdue_installment').toList();
                  var stockNotifs = latestCompanyNotifs.where((n) => n['type'] != 'overdue_installment').toList();

                  return Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
                      const SizedBox(height: 10),
                     TabBar(
  isScrollable: false, 
  labelColor: const Color(0xFF0083B0), 
  unselectedLabelColor: Colors.grey, 
  indicatorColor: const Color(0xFF0083B0),
  labelPadding: EdgeInsets.zero, 
  tabs: [
    Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center, 
          children: [
            const Icon(Icons.shopping_cart, size: 18), 
            const SizedBox(width: 4), 
            const Text("الطلبات", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))
          ]
        ),
      )
    ),
    Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center, 
          children: [
            const Icon(Icons.payments_outlined, size: 18, color: Colors.red), 
            const SizedBox(width: 4), 
            const Text("تأخر التسديد", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 13)),
            if (overdueNotifs.isNotEmpty)
              Container(margin: const EdgeInsets.only(right: 2), padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle), child: Text(overdueNotifs.length.toString(), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)))
          ]
        ),
      )
    ),
    Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center, 
          children: [
            const Icon(Icons.inventory_2_outlined, size: 18), 
            const SizedBox(width: 4), 
            const Text("المخزون", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), 
            if (unreadCompanyNotifsCount > 0) 
              Container(margin: const EdgeInsets.only(right: 2), padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.orange, shape: BoxShape.circle), child: Text(unreadCompanyNotifsCount.toString(), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)))
          ]
        ),
      )
    ),
  ],
),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // === 1. طلبات الشراء ===
                            Obx(() {
                              var pendingOrders = traderCtrl.incomingOrders.where((doc) {
                                var data = doc.data() as Map<String, dynamic>;
                                return data['status'] == 'pending' || data['status'] == 'accepted';
                              }).toList();

                              if (pendingOrders.isEmpty) {
                                return const Center(child: Text("لا توجد طلبات شراء جديدة", style: TextStyle(color: Colors.grey)));
                              }

                              return ListView.builder(
                                itemCount: pendingOrders.length,
                                itemBuilder: (context, index) {
                                  var data = pendingOrders[index].data() as Map<String, dynamic>;
                                  String timeText = '';
                                  if (data['createdAt'] != null) {
                                    DateTime dt = (data['createdAt'] as Timestamp).toDate();
                                    timeText = DateFormat('yyyy/MM/dd - hh:mm a').format(dt).replaceAll('AM', 'ص').replaceAll('PM', 'م');
                                  }
                                  return Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3))]),
                                    child: ListTile(
                                      leading: const Icon(Icons.shopping_cart, color: Colors.blue, size: 30),
                                      title: Text("طلب شراء من: ${data['shopName'] ?? 'محل'}", style: const TextStyle(fontWeight: FontWeight.bold)),
                                      subtitle: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text("طلب: ${data['partName'] ?? ''} (${data['requestedQty'] ?? 1} قطعة)"),
                                          const SizedBox(height: 5),
                                          Row(children: [const Icon(Icons.access_time, size: 12, color: Colors.grey), const SizedBox(width: 4), Text(timeText, style: const TextStyle(fontSize: 11, color: Colors.grey), textDirection: TextDirection.ltr)]),
                                        ],
                                      ),
                              onTap: () {
  Navigator.pop(ctx); 
  
  // 🌟 التنظيف السحري للذاكرة 🌟
  Get.delete<OrdersController>(force: true);
  Get.delete<DeliveryController>(force: true);
  Get.delete<TraderOrdersController>(force: true);

  Future.delayed(const Duration(milliseconds: 150), () {
    Get.offAll(() => const OrdersScreen(initialTab: 2)); 
  });
},
                                    ),
                                  );
                                }
                              );
                            }),
                            
                            // === 2. الأقساط المتأخرة ===
                            overdueNotifs.isEmpty 
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.check_circle_outline, size: 60, color: Colors.green.shade300),
                                      const SizedBox(height: 10),
                                      const Text("لا توجد أقساط متأخرة حالياً", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                                    ],
                                  )
                                ) 
                              : ListView.builder(
                                  itemCount: overdueNotifs.length,
                                  itemBuilder: (context, index) {
                                    var notif = overdueNotifs[index];
                                    String timeText = '';
                                    if (notif['createdAt'] != null) {
                                      DateTime dt = (notif['createdAt'] as Timestamp).toDate();
                                      timeText = DateFormat('yyyy/MM/dd - hh:mm a').format(dt).replaceAll('AM', 'ص').replaceAll('PM', 'م');
                                    }

                                    return Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50, 
                                        borderRadius: BorderRadius.circular(15), 
                                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
                                        border: Border.all(color: Colors.red.shade200),
                                      ),
                                      child: ListTile(
                                        leading: const Icon(Icons.payments_outlined, color: Colors.red, size: 30),
                                        title: Text(
                                          notif['title'] ?? 'تنبيه', 
                                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700)
                                        ),
                                        subtitle: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(notif['body'] ?? '', style: const TextStyle(color: Colors.black87)),
                                            const SizedBox(height: 5),
                                            Row(
                                              children: [
                                                const Icon(Icons.access_time, size: 12, color: Colors.grey), 
                                                const SizedBox(width: 4), 
                                                Text(timeText, style: const TextStyle(fontSize: 11, color: Colors.grey), textDirection: TextDirection.ltr)
                                              ]
                                            ),
                                          ],
                                        ),
                                        trailing: const Icon(Icons.arrow_back_ios_new, size: 16),
                                  onTap: () { 
  String targetOrderId = notif['orderId'] ?? '';
  String targetShopPhone = notif['shopPhone'] ?? '';
  
  Navigator.pop(ctx); 

  Future.delayed(const Duration(milliseconds: 150), () {
    if (targetOrderId.isNotEmpty) {
      Get.to(() => InstallmentScheduleScreen(
        orderId: targetOrderId,
        shopPhone: targetShopPhone,
      ));
    } else {
      // 🌟 تنظيف الذاكرة فقط إذا كنا سننتقل للشاشة الرئيسية 🌟
      Get.delete<OrdersController>(force: true);
      Get.delete<DeliveryController>(force: true);
      Get.delete<TraderOrdersController>(force: true);
      
      Get.offAll(() => const OrdersScreen(initialTab: 3)); 
    }
  });
},                     
                                      ),
                                    );
                                  }
                                ),

                            // === 3. تنبيهات المخزون (نفاد الكمية وغيرها) ===
                            stockNotifs.isEmpty 
                              ? const Center(child: Text("المخزون سليم ولا توجد نواقص", style: TextStyle(color: Colors.grey))) 
                              : ListView.builder(
                                  itemCount: stockNotifs.length,
                                  itemBuilder: (context, index) {
                                    var notif = stockNotifs[index];
                                    String timeText = '';
                                    if (notif['createdAt'] != null) {
                                      DateTime dt = (notif['createdAt'] as Timestamp).toDate();
                                      timeText = DateFormat('yyyy/MM/dd - hh:mm a').format(dt).replaceAll('AM', 'ص').replaceAll('PM', 'م');
                                    }

                                    return Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white, 
                                        borderRadius: BorderRadius.circular(15), 
                                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
                                      ),
                                      child: ListTile(
                                        leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 30),
                                        title: Text(
                                          notif['title'] ?? 'تنبيه', 
                                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)
                                        ),
                                        subtitle: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(notif['body'] ?? '', style: const TextStyle(color: Colors.black54)),
                                            const SizedBox(height: 5),
                                            Row(
                                              children: [
                                                const Icon(Icons.access_time, size: 12, color: Colors.grey), 
                                                const SizedBox(width: 4), 
                                                Text(timeText, style: const TextStyle(fontSize: 11, color: Colors.grey), textDirection: TextDirection.ltr)
                                              ]
                                            ),
                                          ],
                                        ),
                                        trailing: const Icon(Icons.arrow_back_ios_new, size: 16),                                        
                             onTap: () {
  Navigator.pop(ctx); 
  
  // 🌟 التنظيف السحري للذاكرة لضمان عمل الجرس 🌟
  Get.delete<OrdersController>(force: true);
  Get.delete<DeliveryController>(force: true);
  Get.delete<TraderOrdersController>(force: true);

  Future.delayed(const Duration(milliseconds: 150), () {
    int targetTab = int.tryParse(notif['tabIndex']?.toString() ?? '0') ?? 0;   
    String targetId = notif['targetId']?.toString() ?? '';

    // 🌟 بناء الكنترولر من جديد بعد تنظيفه 🌟
    final ordersCtrl = Get.put(OrdersController(), permanent: true);

    if (targetId.isNotEmpty) {
      if (targetTab == 0) {
        ordersCtrl.targetAutoOpenPartId = targetId; 
      } else if (targetTab == 1) {
        ordersCtrl.targetAutoOpenToolId = targetId; 
      }
    }
    
    Get.offAll(() => OrdersScreen(initialTab: targetTab)); 
  });
},                  ),
                                    );
                                  }
                                ),
                          ],
                        ),
                      )
                    ],
                  );
                }
              ),
            ),
          ),
        );
      }
    ),
  );
}