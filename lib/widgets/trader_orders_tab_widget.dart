import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:convert';
import '../controller/trader_orders_controller.dart';
import 'installment_schedule_screen.dart';
import '../controller/orders_controller.dart';

class TraderOrdersTabWidget extends StatefulWidget {
  final bool isPreparedTab;
  const TraderOrdersTabWidget({super.key, this.isPreparedTab = false});

  @override
  State<TraderOrdersTabWidget> createState() => _TraderOrdersTabWidgetState();
}

class _TraderOrdersTabWidgetState extends State<TraderOrdersTabWidget> {
  final TraderOrdersController controller = Get.find<TraderOrdersController>();
  
  int _selectedSubTab = 0; 

  String _generateUniqueCustomerCode(String phone, String fallbackDocId) {
    String digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('964')) digits = '0${digits.substring(3)}';
    if (digits.startsWith('00964')) digits = '0${digits.substring(5)}';

    int? numVal = int.tryParse(digits);
    if (numVal != null && numVal > 0) {
      int obfuscated = numVal ^ 0x5A3C9E1B;
      return obfuscated.abs().toRadixString(36).toUpperCase();
    }
    return fallbackDocId.length >= 6
        ? fallbackDocId.substring(fallbackDocId.length - 6).toUpperCase()
        : fallbackDocId.toUpperCase();
  }

  Future<bool> _adjustInventoryStock(String offerId, int deltaQty) async {
    if (offerId.isEmpty || deltaQty >= 0) return true;
    try {
      final offerSnap = await FirebaseFirestore.instance.collection('market_offers').doc(offerId).get();
      if (!offerSnap.exists) return true;

      final data = offerSnap.data() as Map<String, dynamic>;
      int currentQty = int.tryParse(data['quantity']?.toString() ?? '0') ?? 0;

      if (currentQty < deltaQty.abs()) {
        return false;
      }
      return true;
    } catch (e) {
      return true;
    }
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final String cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final Uri launchUri = Uri(scheme: 'tel', path: cleanPhone);
    try {
      await launchUrl(launchUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'تعذر فتح تطبيق الاتصال',
        backgroundColor: Colors.red,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _showMapOptions(BuildContext context, double lat, double lng) {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                "اختر تطبيق الخرائط",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0A1A2F),
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.map, color: Colors.green, size: 30),
                title: const Text(
                  "خرائط جوجل (Google Maps)",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onTap: () async {
                  Get.back();
                  final Uri url = Uri.parse(
                    'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                  );
                  try {
                    await launchUrl(url, mode: LaunchMode.externalApplication);
                  } catch (e) {}
                },
              ),
              Divider(color: Colors.grey.shade200, thickness: 1.5),
              ListTile(
                leading: const Icon(
                  Icons.navigation,
                  color: Colors.blueAccent,
                  size: 30,
                ),
                title: const Text(
                  "ويز (Waze)",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onTap: () async {
                  Get.back();
                  final Uri url = Uri.parse(
                    'https://waze.com/ul?ll=$lat,$lng&navigate=yes',
                  );
                  try {
                    await launchUrl(url, mode: LaunchMode.externalApplication);
                  } catch (e) {}
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSafeImage(
    String imageString, {
    double? width,
    double? height,
    bool isCircular = false,
    BoxFit fit = BoxFit.cover,
  }) {
    Widget imageWidget;
    if (imageString.isEmpty) {
      imageWidget = Container(
        width: width,
        height: height,
        color: Colors.grey.shade100,
        child: const Icon(Icons.broken_image, color: Colors.grey),
      );
    } else if (imageString.trim().startsWith('http')) {
      imageWidget = CachedNetworkImage(
        imageUrl: imageString.trim(),
        width: width,
        height: height,
        fit: fit,
        placeholder: (context, url) => SizedBox(
          width: width,
          height: height,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFFC79A3B),
            ),
          ),
        ),
        errorWidget: (context, url, error) => Container(
          width: width,
          height: height,
          color: Colors.grey.shade100,
          child: const Icon(Icons.broken_image),
        ),
      );
    } else {
      try {
        String cleanBase64 = imageString.trim().replaceAll(
              RegExp(r'[^a-zA-Z0-9+/=]'),
              '',
            );
        int pad = cleanBase64.length % 4;
        if (pad > 0) cleanBase64 += '=' * (4 - pad);
        imageWidget = Image.memory(
          base64Decode(cleanBase64),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => Container(
            width: width,
            height: height,
            color: Colors.grey.shade100,
            child: const Icon(Icons.broken_image),
          ),
        );
      } catch (e) {
        imageWidget = Container(
          width: width,
          height: height,
          color: Colors.grey.shade100,
          child: const Icon(Icons.broken_image),
        );
      }
    }
    return isCircular
        ? ClipOval(child: imageWidget)
        : ClipRRect(borderRadius: BorderRadius.circular(10), child: imageWidget);
  }

  Widget _buildOrderPartItem(
    Map<String, dynamic> itemData,
    List<dynamic> orderDocs,
    bool isPreparedTab,
    List<dynamic> allShopOrders,
    bool isInstallmentTab,
  ) {
    var orderFullData = orderDocs.first.data() as Map<String, dynamic>;

    String partName = itemData['name'] ?? 'غير محدد';
    String modelName = 'عنصر من السلة';
    int price = (itemData['price'] as num?)?.toInt() ?? 0;
    int totalItemQuantity = (itemData['quantity'] as num?)?.toInt() ?? 1;

    List<String> validImages = [];
    String img1 = (itemData['imagePath'] ?? '').toString().trim();
    if (img1.isNotEmpty && img1.length > 5) validImages.add(img1);

    bool isPicked = itemData['isPicked'] ?? false;
    String timeText = 'وقت غير محدد';
    if (orderFullData['createdAt'] != null) {
      DateTime dt = (orderFullData['createdAt'] as Timestamp).toDate();
      timeText = DateFormat('yyyy/MM/dd - hh:mm a')
          .format(dt)
          .replaceAll('AM', 'ص')
          .replaceAll('PM', 'م');
    }

    Widget buildStatField(String label, String value, MaterialColor color) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6.0),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            labelStyle: const TextStyle(
              color: Color(0xFF2C3E50),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
            floatingLabelAlignment: FloatingLabelAlignment.start,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: isPicked ? color.shade100 : color.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              value,
              style: TextStyle(
                color: color.shade800,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 300,
      margin: const EdgeInsets.only(
        top: 2.0,
        bottom: 0.0,
        right: 8.0,
        left: 8.0,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isPicked ? Colors.green.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isPicked ? Colors.green.shade400 : Colors.grey.shade300,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            timeText,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.bold,
            ),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Divider(color: Colors.grey.shade400, thickness: 1)),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isPicked
                      ? Colors.green.shade100
                      : Colors.blueGrey.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  partName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2C3E50),
                    fontSize: 15,
                  ),
                ),
              ),
              Expanded(child: Divider(color: Colors.grey.shade400, thickness: 1)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    buildStatField("الصنف", modelName, Colors.blue),
                    if (!isInstallmentTab)
                      buildStatField("العدد", "$totalItemQuantity", Colors.orange),
                    if (isInstallmentTab)
                      buildStatField(
                        "القسط",
                        "${itemData['monthlyInstallment']} د.ع / ${itemData['monthsCount']} ش",
                        Colors.orange,
                      ),
                    buildStatField(
                      "السعر الكلي",
                      NumberFormat('#,###').format(price * totalItemQuantity),
                      Colors.green,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: 170,
                  child: validImages.isEmpty
                      ? Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.blueGrey.shade200,
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            Icons.image,
                            color: Colors.blueGrey,
                            size: 40,
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: _buildSafeImage(
                            validImages[0],
                            isCircular: false,
                            fit: BoxFit.cover,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (!isPreparedTab && !isInstallmentTab) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isPicked ? Colors.green : Colors.blueGrey.shade50,
                  foregroundColor:
                      isPicked ? Colors.white : const Color(0xFF0083B0),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: isPicked ? Colors.green : Colors.blueGrey.shade200,
                    ),
                  ),
                ),
                onPressed: () async {
                  try {
                    bool newState = !isPicked;
                    String offerId = (itemData['offerId'] ?? '').toString();

                    if (newState == true) {
                      bool stockUpdated = await _adjustInventoryStock(
                        offerId,
                        -totalItemQuantity,
                      );
                      if (!stockUpdated) {
                        Get.snackbar(
                          'نفدت الكمية ⚠️',
                          'عذراً، الكمية المطلوبة من ($partName) غير متوفرة في المخزن حالياً!',
                          backgroundColor: Colors.red,
                          colorText: Colors.white,
                        );
                        return;
                      }

                      List<Future> updates = [];
                      for (var doc in orderDocs) {
                        var data = doc.data() as Map<String, dynamic>;
                        List<dynamic> items = List.from(data['items'] ?? []);
                        for (int i = 0; i < items.length; i++) {
                          if (items[i]['name'] == partName) {
                            items[i]['isPicked'] = true;
                          }
                        }
                        updates.add(
                          FirebaseFirestore.instance
                              .collection('market_orders')
                              .doc(doc.id)
                              .update({'items': items}),
                        );
                      }
                      await Future.wait(updates);

                      bool allOthersPicked = true;
                      for (var doc in allShopOrders) {
                        var data = doc.data() as Map<String, dynamic>;
                        List<dynamic> items = data['items'] ?? [];
                        for (var item in items) {
                          if (item['name'] == partName) continue;
                          if (item['isPicked'] != true) {
                            allOthersPicked = false;
                            break;
                          }
                        }
                        if (!allOthersPicked) break;
                      }

                      if (allOthersPicked) {
                        String batchId = DateFormat('yyyy-MM-dd_HH:mm')
                            .format(DateTime.now());
                        List<Future> finalUpdates = [];
                        for (var doc in allShopOrders) {
                          finalUpdates.add(
                            FirebaseFirestore.instance
                                .collection('market_orders')
                                .doc(doc.id)
                                .update({
                              'status': 'prepared',
                              'batchId': batchId,
                            }),
                          );
                        }
                        await Future.wait(finalUpdates);
                        Get.snackbar(
                          'اكتمل التجهيز',
                          'تم خصم المخزون ونقل الحاوية بالكامل إلى قسم تم التجهيز',
                          backgroundColor: Colors.green,
                          colorText: Colors.white,
                        );
                      }
                    } else {
                      await _adjustInventoryStock(offerId, totalItemQuantity);

                      List<Future> updates = [];
                      for (var doc in orderDocs) {
                        var data = doc.data() as Map<String, dynamic>;
                        List<dynamic> items = List.from(data['items'] ?? []);
                        for (int i = 0; i < items.length; i++) {
                          if (items[i]['name'] == partName) {
                            items[i]['isPicked'] = false;
                          }
                        }
                        updates.add(
                          FirebaseFirestore.instance
                              .collection('market_orders')
                              .doc(doc.id)
                              .update({'items': items}),
                        );
                      }
                      await Future.wait(updates);
                    }
                  } catch (e) {
                    Get.snackbar(
                      'خطأ',
                      'حدث خطأ أثناء التحديث',
                      backgroundColor: Colors.red,
                      colorText: Colors.white,
                    );
                  }
                },
                icon: Icon(
                  isPicked ? Icons.check_circle : Icons.check,
                  size: 20,
                ),
                label: Text(
                  isPicked ? "تم التجهيز (صح) ✔️" : "تجهيز",
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
          if (!isPreparedTab && isInstallmentTab) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () {
                  int selectedMinutes = 5;
                  TextEditingController minuteController =
                      TextEditingController(text: "5");

                  Get.defaultDialog(
                    title: "تحديد وقت الاستحقاق (دقائق)",
                    titleStyle: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0A1A2F),
                      fontSize: 16,
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          "حدد (بالدقائق) متى تريد أن يحين موعد القسط الأول، وسيقوم النظام بتطبيق هذا الفارق على باقي الأقساط متتالية.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14),
                        ),
                        const SizedBox(height: 15),
                        TextField(
                          controller: minuteController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            labelText: "عدد الدقائق للقسط الأول",
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                          onChanged: (val) {
                            int? min = int.tryParse(val);
                            if (min != null && min > 0) {
                              selectedMinutes = min;
                            }
                          },
                        ),
                      ],
                    ),
                    textConfirm: "تأكيد ونقل",
                    textCancel: "إلغاء",
                    confirmTextColor: Colors.white,
                    buttonColor: Colors.green,
                    cancelTextColor: Colors.red,
                    onConfirm: () async {
                      Get.back();
                      try {
                        String offerId = (itemData['offerId'] ?? '').toString();
                        bool stockUpdated = await _adjustInventoryStock(
                          offerId,
                          -1,
                        );
                        if (!stockUpdated) {
                          Get.snackbar(
                            'نفدت الكمية ⚠️',
                            'عذراً، هذا الجهاز ($partName) نفد من المخزن ولا يمكن تجهيزه!',
                            backgroundColor: Colors.red,
                            colorText: Colors.white,
                          );
                          return;
                        }

                        String batchId = DateFormat('yyyy-MM-dd_HH:mm')
                            .format(DateTime.now());

                        final ordersCtrl = Get.find<OrdersController>();
                        String currentShopName = ordersCtrl.shopData['name'] ??
                            ordersCtrl.shopData['shopName'] ??
                            'محل صيانة';
                        String currentShopPhone =
                            ordersCtrl.shopData['phone'] ?? 'غير متوفر';
                        double? shopLat =
                            ordersCtrl.shopData['latitude']?.toDouble();
                        double? shopLng =
                            ordersCtrl.shopData['longitude']?.toDouble();

                        for (var order in orderDocs) {
                          var orderData = order.data() as Map<String, dynamic>;
                          List<dynamic> dbItems = List.from(
                            orderData['items'] ?? [],
                          );
                          String customerPhone =
                              orderData['customerPhone'] ?? '';

                          int targetIndex = -1;
                          for (int i = 0; i < dbItems.length; i++) {
                            if (dbItems[i]['name'] == partName &&
                                dbItems[i]['isPicked'] != true) {
                              targetIndex = i;
                              break;
                            }
                          }

                          if (targetIndex != -1) {
                            int currentQty =
                                (dbItems[targetIndex]['quantity'] as num?)
                                        ?.toInt() ??
                                    1;
                            String targetOrderId = order.id;

                            if (dbItems.length == 1 && currentQty == 1) {
                              dbItems[targetIndex]['isPicked'] = true;
                              await FirebaseFirestore.instance
                                  .collection('market_orders')
                                  .doc(order.id)
                                  .update({
                                'status': 'prepared',
                                'batchId': batchId,
                                'items': dbItems,
                                'installmentDueDay': selectedMinutes,
                                'createdAt': Timestamp.now(),
                                'shopName': currentShopName,
                                'shopPhone': currentShopPhone,
                                'shopLatitude': shopLat,
                                'shopLongitude': shopLng,
                              });
                            } else {
                              Map<String, dynamic> newOrderData =
                                  Map<String, dynamic>.from(orderData);

                              Map<String, dynamic> singlePreparedItem =
                                  Map<String, dynamic>.from(
                                    dbItems[targetIndex],
                                  );
                              singlePreparedItem['quantity'] = 1;
                              singlePreparedItem['isPicked'] = true;

                              newOrderData['status'] = 'prepared';
                              newOrderData['batchId'] = batchId;
                              newOrderData['installmentDueDay'] =
                                  selectedMinutes;
                              newOrderData['items'] = [singlePreparedItem];
                              newOrderData['createdAt'] = Timestamp.now();
                              newOrderData['shopName'] = currentShopName;
                              newOrderData['shopPhone'] = currentShopPhone;
                              newOrderData['shopLatitude'] = shopLat;
                              newOrderData['shopLongitude'] = shopLng;

                              var newDoc = await FirebaseFirestore.instance
                                  .collection('market_orders')
                                  .add(newOrderData);
                              targetOrderId = newDoc.id;

                              if (currentQty > 1) {
                                dbItems[targetIndex]['quantity'] =
                                    currentQty - 1;
                              } else {
                                dbItems.removeAt(targetIndex);
                              }

                              await FirebaseFirestore.instance
                                  .collection('market_orders')
                                  .doc(order.id)
                                  .update({
                                'items': dbItems,
                              });
                            }

                            if (customerPhone.isNotEmpty) {
                              await FirebaseFirestore.instance
                                  .collection('customer_notifications')
                                  .add({
                                'title': 'تمت الموافقة على القسط 🎉',
                                'body':
                                    'تمت الموافقة على ($partName) من $currentShopName. افتح التطبيق لمشاهدة الجدول.',
                                'customerPhone': customerPhone,
                                'type': 'installment_approval',
                                'orderId': targetOrderId,
                                'createdAt': Timestamp.now(),
                              });
                            }
                          }
                        }
                        Get.snackbar(
                          'اكتمل التجهيز',
                          'تم التجهيز وإرسال معلومات العقد للزبون بنجاح',
                          backgroundColor: Colors.green,
                          colorText: Colors.white,
                        );
                      } catch (e) {
                        Get.snackbar(
                          'خطأ',
                          'حدث خطأ أثناء النقل',
                          backgroundColor: Colors.red,
                          colorText: Colors.white,
                        );
                      }
                    },
                  );
                },
                icon: const Icon(Icons.check_circle, size: 20),
                label: const Text(
                  "تمت التجهيز والنقل",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 15.0,
              vertical: 10.0,
            ),
            child: Container(
              height: 45,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                children: [
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    alignment: _selectedSubTab == 0
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedSubTab = 0),
                          behavior: HitTestBehavior.opaque,
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 250),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: _selectedSubTab == 0
                                    ? Colors.green.shade700
                                    : Colors.black54,
                              ),
                              child: const Text("طلبات النقدي"),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedSubTab = 1),
                          behavior: HitTestBehavior.opaque,
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 250),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: _selectedSubTab == 1
                                    ? Colors.green.shade700
                                    : Colors.black54,
                              ),
                              child: const Text("طلبات الأقساط"),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(
                  child: CircularProgressIndicator(color: Color(0xFFC79A3B)),
                );
              }

              var displayedOrders = controller.incomingOrders.where((doc) {
                var data = doc.data() as Map<String, dynamic>;
                String status = data['status'] ?? 'pending';
                String orderType = data['orderType'] ?? 'cash';

                bool isStatusMatch = widget.isPreparedTab
                    ? (status == 'prepared')
                    : (status == 'pending' || status == 'accepted');
                bool isTypeMatch =
                    (_selectedSubTab == 0 && orderType != 'installment') ||
                        (_selectedSubTab == 1 && orderType == 'installment');

                return isStatusMatch && isTypeMatch;
              }).toList();

              if (displayedOrders.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inbox, size: 80, color: Colors.grey.shade400),
                      const SizedBox(height: 15),
                      Text(
                        widget.isPreparedTab
                            ? "لا توجد طلبات مجهزة هنا"
                            : "لا توجد طلبات واردة حالياً في هذا القسم",
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                );
              }

              Map<String, List<dynamic>> groupedOrders = {};
              for (var doc in displayedOrders) {
                var data = doc.data() as Map<String, dynamic>;
                String phone =
                    data['customerPhone'] ?? data['technicianPhone'] ?? 'unknown';
                String uniqueKey = phone;

                if (!groupedOrders.containsKey(uniqueKey)) {
                  groupedOrders[uniqueKey] = [];
                }
                groupedOrders[uniqueKey]!.add(doc);
              }
              var groupedList = groupedOrders.entries.toList();

              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: groupedList.length,
                itemBuilder: (context, index) {
                  var group = groupedList[index];
                  String shopPhone = group.key.split('_')[0];
                  List<dynamic> shopOrders = group.value;
                  bool isInstallmentTab = _selectedSubTab == 1;

                  if (widget.isPreparedTab && isInstallmentTab) {
                    return InstallmentScheduleScreen(
                      orderId: shopOrders.first.id,
                      shopPhone: shopPhone,
                    );
                  }

                  var firstOrderData =
                      shopOrders.first.data() as Map<String, dynamic>;
                  String firstDocId = shopOrders.first.id.toString();

             // 🌟 توليد كود فريد مستحيل التكرار مشتق من رقم هاتف الزبون 🌟
                  String uniqueCustomerCode = _generateUniqueCustomerCode(shopPhone, firstDocId);

                  String realCustomerName = firstOrderData['customerName'] ??
                      firstOrderData['technicianName'] ??
                      'زبون جديد';
                  String rawGov = firstOrderData['governorate'] ?? 'النجف';
                  String rawDistrict = firstOrderData['district'] ?? 'المركز';
                  String rawSubDistrict = firstOrderData['subDistrict'] ?? '';
                  String realAddress = rawSubDistrict.isNotEmpty
                      ? "$rawGov - $rawDistrict - $rawSubDistrict"
                      : "$rawGov - $rawDistrict";

                  // 🌟 يظهر فقط: "الزبون: #الكود" وتحتها "البيانات والموقع محفوظة لدى الإدارة" 🌟
                  String headerTitle = isInstallmentTab
                      ? realCustomerName
                      : "الزبون: #$uniqueCustomerCode";
                  String headerSubtitle = isInstallmentTab
                      ? realAddress
                      : "البيانات والموقع محفوظة لدى الإدارة";
                  String displayPhone = isInstallmentTab ? shopPhone : '';
                  double? lat = isInstallmentTab
                      ? (firstOrderData['latitude']?.toDouble() ??
                          firstOrderData['shopLatitude']?.toDouble())
                      : null;
                  double? lng = isInstallmentTab
                      ? (firstOrderData['longitude']?.toDouble() ??
                          firstOrderData['shopLongitude']?.toDouble())
                      : null;

                  int totalShopPrice = 0;
                  int totalItemsCount = 0;
                  for (var order in shopOrders) {
                    var orderData = order.data() as Map<String, dynamic>;
                    totalShopPrice +=
                        (orderData['totalPrice'] as num?)?.toInt() ?? 0;
                    List<dynamic> items = orderData['items'] ?? [];
                    for (var item in items) {
                      totalItemsCount +=
                          (item['quantity'] as num?)?.toInt() ?? 1;
                    }
                  }

                  Color activeColor = widget.isPreparedTab
                      ? Colors.green
                      : (isInstallmentTab
                          ? Colors.deepOrange
                          : const Color(0xFF0083B0));

                  return Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: activeColor, width: 2.0),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                activeColor.withOpacity(0.15),
                                Colors.white,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(14),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          isInstallmentTab
                                              ? Icons.person
                                              : Icons.badge_outlined,
                                          size: 16,
                                          color: const Color(0xFF0A1A2F),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          headerTitle,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0A1A2F),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          isInstallmentTab
                                              ? Icons.location_on
                                              : Icons.lock_outline,
                                          size: 14,
                                          color: activeColor,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            headerSubtitle,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: activeColor,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Builder(
                          builder: (context) {
                            Map<String, Map<String, dynamic>> mergedItems = {};
                            Map<String, List<dynamic>> orderDocsForItems = {};

                            for (var order in shopOrders) {
                              var orderData =
                                  order.data() as Map<String, dynamic>;
                              List<dynamic> items = orderData['items'] ?? [];

                              for (int itemIndex = 0;
                                  itemIndex < items.length;
                                  itemIndex++) {
                                var item = items[itemIndex];
                                String itemName = item['name'] ?? 'غير محدد';
                                bool isItemPicked = item['isPicked'] ?? false;
                                int qty = (item['quantity'] as num?)?.toInt() ?? 1;

                                if (isInstallmentTab && !widget.isPreparedTab) {
                                  for (int q = 0; q < qty; q++) {
                                    String mergeKey =
                                        "${order.id}_${itemIndex}_$q";
                                    Map<String, dynamic> singleItem =
                                        Map<String, dynamic>.from(item);
                                    singleItem['quantity'] = 1;
                                    mergedItems[mergeKey] = singleItem;
                                    orderDocsForItems[mergeKey] = [order];
                                  }
                                } else {
                                  String mergeKey = "${itemName}_$isItemPicked";
                                  if (mergedItems.containsKey(mergeKey)) {
                                    int currentQty =
                                        (mergedItems[mergeKey]!['quantity']
                                                    as num?)
                                                ?.toInt() ??
                                            1;
                                    mergedItems[mergeKey]!['quantity'] =
                                        currentQty + qty;
                                    orderDocsForItems[mergeKey]!.add(order);
                                  } else {
                                    mergedItems[mergeKey] =
                                        Map<String, dynamic>.from(item);
                                    orderDocsForItems[mergeKey] = [order];
                                  }
                                }
                              }
                            }

                            final List<String> mergedKeys =
                                mergedItems.keys.toList();
                            final List<Widget> itemsList = mergedKeys.map((key) {
                              return _buildOrderPartItem(
                                mergedItems[key]!,
                                orderDocsForItems[key]!,
                                widget.isPreparedTab,
                                shopOrders,
                                isInstallmentTab,
                              );
                            }).toList();

                            PageController pageController = PageController();
                            RxInt currentPage = 0.obs;

                            double maxCardHeight = 280;
                            if (!widget.isPreparedTab) maxCardHeight = 380;

                            Widget buildPriceBox(
                              String label,
                              String value,
                              Color labelColor,
                            ) {
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4.0,
                                  ),
                                  child: InputDecorator(
                                    decoration: InputDecoration(
                                      labelText: label,
                                      labelStyle: TextStyle(
                                        color: labelColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10,
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 8,
                                      ),
                                      floatingLabelAlignment:
                                          FloatingLabelAlignment.center,
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        borderSide: BorderSide(
                                          color: Colors.grey.shade400,
                                          width: 1.2,
                                        ),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.center,
                                      child: Text(
                                        value,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: Colors.black87,
                                        ),
                                        textDirection: TextDirection.ltr,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }

                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxHeight: maxCardHeight,
                                        ),
                                        child: itemsList.length > 1
                                            ? PageView(
                                                controller: pageController,
                                                physics:
                                                    const BouncingScrollPhysics(),
                                                onPageChanged: (index) =>
                                                    currentPage.value = index,
                                                children: itemsList
                                                    .map(
                                                      (item) => Align(
                                                        alignment: Alignment
                                                            .bottomCenter,
                                                        child: item,
                                                      ),
                                                    )
                                                    .toList(),
                                              )
                                            : Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: itemsList.isNotEmpty
                                                    ? itemsList.first
                                                    : const SizedBox(),
                                              ),
                                      ),
                                      if (itemsList.length > 1)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4.0,
                                          ),
                                          child: Obx(
                                            () => Text(
                                              "${currentPage.value + 1} / ${itemsList.length}",
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF2C3E50),
                                              ),
                                              textDirection: TextDirection.ltr,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 15,
                                    right: 15,
                                    bottom: 15,
                                    top: 8,
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          buildPriceBox(
                                            "عدد القطع الكلي",
                                            "$totalItemsCount",
                                            Colors.blueGrey,
                                          ),
                                          buildPriceBox(
                                            "السعر الكلي للقطع",
                                            NumberFormat('#,###')
                                                .format(totalShopPrice),
                                            Colors.blueGrey,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 15),

                                      // أزرار الاتصال والموقع تظهر فقط في طلبات الأقساط
                                      if (isInstallmentTab) ...[
                                        Row(
                                          children: [
                                            if (displayPhone.isNotEmpty)
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        const Color(0xFF0A1A2F),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      vertical: 10,
                                                    ),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        8,
                                                      ),
                                                    ),
                                                    elevation: 0,
                                                  ),
                                                  onPressed: () =>
                                                      _makePhoneCall(
                                                    displayPhone,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.call,
                                                    color: Colors.white,
                                                    size: 18,
                                                  ),
                                                  label: const Text(
                                                    "اتصال",
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (displayPhone.isNotEmpty &&
                                                lat != null)
                                              const SizedBox(width: 10),
                                            if (lat != null && lng != null)
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.white,
                                                    side: const BorderSide(
                                                      color: Color(0xFF0A1A2F),
                                                      width: 1.5,
                                                    ),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      vertical: 10,
                                                    ),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        8,
                                                      ),
                                                    ),
                                                    elevation: 0,
                                                  ),
                                                  onPressed: () =>
                                                      _showMapOptions(
                                                    context,
                                                    lat,
                                                    lng,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.location_on,
                                                    color: Color(0xFF0A1A2F),
                                                    size: 18,
                                                  ),
                                                  label: const Text(
                                                    "الموقع",
                                                    style: TextStyle(
                                                      color: Color(0xFF0A1A2F),
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],

                                      if (!widget.isPreparedTab &&
                                          isInstallmentTab) ...[
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.red.shade50,
                                              foregroundColor:
                                                  Colors.red.shade700,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                side: BorderSide(
                                                  color: Colors.red.shade200,
                                                ),
                                              ),
                                            ),
                                            onPressed: () {
                                              Get.defaultDialog(
                                                title: "تأكيد الحذف",
                                                titleStyle: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red,
                                                  fontSize: 18,
                                                ),
                                                middleText:
                                                    "هل أنت متأكد من حذف هذه القطعة الظاهرة حالياً فقط؟",
                                                textConfirm: "نعم، احذف",
                                                textCancel: "إلغاء",
                                                confirmTextColor: Colors.white,
                                                buttonColor: Colors.red,
                                                cancelTextColor: Colors.black87,
                                                radius: 12,
                                                onConfirm: () async {
                                                  Get.back();
                                                  try {
                                                    if (mergedKeys.isEmpty) {
                                                      return;
                                                    }
                                                    int currentIndex =
                                                        currentPage.value;
                                                    if (currentIndex >=
                                                        mergedKeys.length) {
                                                      currentIndex = 0;
                                                    }

                                                    String activeKey =
                                                        mergedKeys[currentIndex];
                                                    var targetItemData =
                                                        mergedItems[activeKey]!;
                                                    var targetOrderDocs =
                                                        orderDocsForItems[
                                                            activeKey]!;
                                                    String partName =
                                                        targetItemData['name'] ??
                                                            '';

                                                    for (var orderDoc
                                                        in targetOrderDocs) {
                                                      var orderDocSnap =
                                                          await FirebaseFirestore
                                                              .instance
                                                              .collection(
                                                                'market_orders',
                                                              )
                                                              .doc(orderDoc.id)
                                                              .get();
                                                      if (!orderDocSnap.exists) {
                                                        continue;
                                                      }

                                                      var orderData =
                                                          orderDocSnap.data()
                                                              as Map<String,
                                                                  dynamic>;
                                                      List<dynamic> dbItems =
                                                          List.from(
                                                        orderData['items'] ??
                                                            [],
                                                      );

                                                      int targetIndex = -1;
                                                      for (int i = 0;
                                                          i < dbItems.length;
                                                          i++) {
                                                        if (dbItems[i]['name'] ==
                                                            partName) {
                                                          targetIndex = i;
                                                          break;
                                                        }
                                                      }

                                                      if (targetIndex != -1) {
                                                        int currentQty = (dbItems[
                                                                        targetIndex]
                                                                    ['quantity']
                                                                as num?)
                                                            ?.toInt() ??
                                                            1;
                                                        if (currentQty > 1) {
                                                          dbItems[targetIndex]
                                                                  ['quantity'] =
                                                              currentQty - 1;
                                                          await FirebaseFirestore
                                                              .instance
                                                              .collection(
                                                                'market_orders',
                                                              )
                                                              .doc(orderDoc.id)
                                                              .update({
                                                            'items': dbItems,
                                                          });
                                                        } else {
                                                          dbItems.removeAt(
                                                            targetIndex,
                                                          );
                                                          if (dbItems.isEmpty) {
                                                            var notifs =
                                                                await FirebaseFirestore
                                                                    .instance
                                                                    .collection(
                                                                      'company_notifications',
                                                                    )
                                                                    .where(
                                                                      'orderId',
                                                                      isEqualTo:
                                                                          orderDoc
                                                                              .id,
                                                                    )
                                                                    .get();
                                                            for (var notifDoc
                                                                in notifs
                                                                    .docs) {
                                                              await notifDoc
                                                                  .reference
                                                                  .delete();
                                                            }
                                                            await FirebaseFirestore
                                                                .instance
                                                                .collection(
                                                                  'market_orders',
                                                                )
                                                                .doc(
                                                                  orderDoc.id,
                                                                )
                                                                .delete();
                                                          } else {
                                                            await FirebaseFirestore
                                                                .instance
                                                                .collection(
                                                                  'market_orders',
                                                                )
                                                                .doc(
                                                                  orderDoc.id,
                                                                )
                                                                .update({
                                                              'items': dbItems,
                                                            });
                                                          }
                                                        }
                                                      }
                                                    }
                                                    Get.snackbar(
                                                      'نجاح',
                                                      'تم حذف القطعة الظاهرة بنجاح',
                                                      backgroundColor:
                                                          Colors.green,
                                                      colorText: Colors.white,
                                                    );
                                                  } catch (e) {
                                                    Get.snackbar(
                                                      'خطأ',
                                                      'حدث خطأ أثناء محاولة الحذف',
                                                      backgroundColor:
                                                          Colors.red,
                                                      colorText: Colors.white,
                                                    );
                                                  }
                                                },
                                              );
                                            },
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 20,
                                            ),
                                            label: const Text(
                                              "حذف هذه القطعة",
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],

                                      if (!widget.isPreparedTab &&
                                          !isInstallmentTab) ...[
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.red.shade50,
                                              foregroundColor:
                                                  Colors.red.shade700,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                side: BorderSide(
                                                  color: Colors.red.shade200,
                                                ),
                                              ),
                                            ),
                                            onPressed: () {
                                              Get.defaultDialog(
                                                title: "تأكيد الحذف",
                                                titleStyle: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red,
                                                  fontSize: 18,
                                                ),
                                                middleText:
                                                    "هل أنت متأكد من حذف هذا الطلب بالكامل بجميع قطعه؟",
                                                textConfirm: "حذف",
                                                textCancel: "إلغاء",
                                                confirmTextColor: Colors.white,
                                                buttonColor: Colors.red,
                                                cancelTextColor: Colors.black87,
                                                radius: 12,
                                                onConfirm: () async {
                                                  Get.back();
                                                  try {
                                                    List<Future> deletes = [];
                                                    for (var order
                                                        in shopOrders) {
                                                      var notifs =
                                                          await FirebaseFirestore
                                                              .instance
                                                              .collection(
                                                                'company_notifications',
                                                              )
                                                              .where(
                                                                'orderId',
                                                                isEqualTo:
                                                                    order.id,
                                                              )
                                                              .get();
                                                      for (var doc
                                                          in notifs.docs) {
                                                        deletes.add(
                                                          doc.reference
                                                              .delete(),
                                                        );
                                                      }
                                                      deletes.add(
                                                        FirebaseFirestore
                                                            .instance
                                                            .collection(
                                                              'market_orders',
                                                            )
                                                            .doc(order.id)
                                                            .delete(),
                                                      );
                                                    }
                                                    await Future.wait(deletes);
                                                    Get.snackbar(
                                                      'نجاح',
                                                      'تم حذف الطلب وإشعاراته بنجاح',
                                                      backgroundColor:
                                                          Colors.green,
                                                      colorText: Colors.white,
                                                    );
                                                  } catch (e) {
                                                    Get.snackbar(
                                                      'خطأ',
                                                      'حدث خطأ أثناء محاولة الحذف',
                                                      backgroundColor:
                                                          Colors.red,
                                                      colorText: Colors.white,
                                                    );
                                                  }
                                                },
                                              );
                                            },
                                            icon: const Icon(
                                              Icons.delete_forever,
                                              size: 20,
                                            ),
                                            label: const Text(
                                              "حذف الطلب",
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],

                                      if (widget.isPreparedTab) ...[
                                        if (isInstallmentTab) ...[
                                          const SizedBox(height: 10),
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF0083B0),
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 12,
                                                ),
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                              onPressed: () {
                                                Get.to(
                                                  () =>
                                                      InstallmentScheduleScreen(
                                                    orderId:
                                                        shopOrders.first.id,
                                                    shopPhone: shopPhone,
                                                  ),
                                                );
                                              },
                                              icon: const Icon(
                                                Icons.calendar_month,
                                                size: 20,
                                              ),
                                              label: const Text(
                                                "إدارة جدول الأقساط للزبون",
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.red.shade50,
                                              foregroundColor:
                                                  Colors.red.shade700,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                side: BorderSide(
                                                  color: Colors.red.shade200,
                                                ),
                                              ),
                                            ),
                                            onPressed: () {
                                              Get.defaultDialog(
                                                title: "تأكيد الحذف",
                                                titleStyle: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red,
                                                  fontSize: 18,
                                                ),
                                                middleText:
                                                    "هل أنت متأكد من حذف الحاوية بالكامل بجميع قطعها؟",
                                                textConfirm: "حذف الكل",
                                                textCancel: "إلغاء",
                                                confirmTextColor: Colors.white,
                                                buttonColor: Colors.red,
                                                cancelTextColor: Colors.black87,
                                                radius: 12,
                                                onConfirm: () async {
                                                  Get.back();
                                                  try {
                                                    List<Future> deletes = [];
                                                    for (var order
                                                        in shopOrders) {
                                                      var notifs =
                                                          await FirebaseFirestore
                                                              .instance
                                                              .collection(
                                                                'company_notifications',
                                                              )
                                                              .where(
                                                                'orderId',
                                                                isEqualTo:
                                                                    order.id,
                                                              )
                                                              .get();
                                                      for (var doc
                                                          in notifs.docs) {
                                                        deletes.add(
                                                          doc.reference
                                                              .delete(),
                                                        );
                                                      }
                                                      deletes.add(
                                                        FirebaseFirestore
                                                            .instance
                                                            .collection(
                                                              'market_orders',
                                                            )
                                                            .doc(order.id)
                                                            .delete(),
                                                      );
                                                    }
                                                    await Future.wait(deletes);
                                                    Get.snackbar(
                                                      'نجاح',
                                                      'تم حذف الحاوية وإشعاراتها بنجاح',
                                                      backgroundColor:
                                                          Colors.green,
                                                      colorText: Colors.white,
                                                    );
                                                  } catch (e) {}
                                                },
                                              );
                                            },
                                            icon: const Icon(
                                              Icons.delete_forever,
                                              size: 20,
                                            ),
                                            label: const Text(
                                              "حذف الحاوية بالكامل",
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }
}