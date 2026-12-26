import 'cash_product.dart';
import 'cash_item_pager.dart';
import 'shop_tracking.dart';
import 'retail_preparation_client.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:convert';
import '../controller/trader_orders_controller.dart';
import 'installment_schedule_screen.dart';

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

  bool _preparingOrders = false;

  Future<void> _requestPreparation({
    required String mode,
    required List<dynamic> orders,
    required List<dynamic> selected,
    required String itemName,
    String? offerId,
    bool picked = true,
    int? dueDay,
    int? unit,
    int? line,
  }) async {
    if (_preparingOrders) return;
    setState(() => _preparingOrders = true);
    try {
      final user = controller.verifiedMerchant;
      if (user == null) throw StateError('سجّل الدخول إلى حساب المحل المعتمد.');
      final prepared = await prepareMarketOrders(
        merchant: user,
        mode: mode,
        orderIds: orders.map<String>((doc) => doc.id as String).toList(),
        selectedIds: selected.map<String>((doc) => doc.id as String).toList(),
        itemName: itemName,
        offerId: offerId,
        batchId: DateFormat('yyyy-MM-dd_HH:mm').format(DateTime.now()),
        picked: picked,
        dueDay: dueDay,
        unit: unit,
        line: line,
      );
      if (mounted && prepared > 0) {
        final unavailable = mode == 'cash_out_of_stock';
        Get.snackbar(
          unavailable ? 'نفدت الكمية' : 'اكتمل التجهيز',
          unavailable
              ? 'تم إبلاغ الأدمن بعدم توفر القطعة.'
              : 'تم خصم الكمية وتأكيد تجهيز القطعة.',
          backgroundColor: unavailable ? Colors.orange : Colors.green,
          colorText: Colors.white,
        );
      }
    } catch (error) {
      if (mounted) {
        Get.snackbar(
            'تعذّر التجهيز',
            error is StateError
                ? error.message
                : 'حدّث القائمة وحاول مرة ثانية.',
            backgroundColor: Colors.red,
            colorText: Colors.white);
      }
    } finally {
      if (mounted) setState(() => _preparingOrders = false);
    }
  }

  Widget _orderStatusButton(List<dynamic> orders, String status) {
    final delivered = status == 'delivered';
    final label = delivered ? 'تأكيد التسليم' : 'رفض الطلب';
    final available = orders
        .where((doc) {
          final current = doc.data()['status'];
          return delivered
              ? current == 'prepared'
              : ((current == 'pending' || current == 'accepted') &&
                  doc.data()['merchantPreparedLines'] == null &&
                  doc.data()['merchantOutOfStockLines'] == null &&
                  doc.data()['fulfillmentBatchId'] == null);
        })
        .map<String>((doc) => doc.id as String)
        .toList();
    if (available.isEmpty) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(label),
            content: Text(delivered
                ? 'تأكيد تسليم الطلبات المحددة (${available.length}).'
                : 'تأكيد رفض الطلبات المحددة (${available.length}).'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('تراجع')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(label)),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        try {
          await controller.updateOrderStatus(available, status);
          if (mounted)
            Get.snackbar(
                'تم', delivered ? 'تم تأكيد التسليم.' : 'تم رفض الطلب.');
        } catch (_) {
          if (mounted)
            Get.snackbar('تعذّر تحديث الطلب', 'حدّث القائمة وحاول مرة ثانية.');
        }
      },
      icon: Icon(delivered ? Icons.done_all : Icons.cancel_outlined),
      label: Text(label),
    );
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
        : ClipRRect(
            borderRadius: BorderRadius.circular(10), child: imageWidget);
  }

  Widget _cashCard(List<dynamic> docs, String code, String groupId) {
    const teal = Color(0xff00645b);
    final first = docs.first.data() as Map;
    final created = docs
        .map((d) => d.data()['createdAt'])
        .whereType<Timestamp>()
        .map((t) => t.toDate())
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final date = created == null
        ? '—'
        : DateFormat('dd/MM/yyyy', 'en_US').format(created);
    final units = <({
      dynamic doc,
      Map item,
      int index,
      int unit,
      bool done,
      bool missing
    })>[];
    int total = 0;
    for (final doc in docs) {
      final data = doc.data() as Map;
      final items = data['items'] as List? ?? [];
      for (final entry in items.asMap().entries) {
        final item = entry.value as Map;
        final id = item['offerId']?.toString() ?? '';
        final key = id.isEmpty ? 'legacy:${entry.key}' : 'offer:$id';
        final missing = data['merchantOutOfStockLines']?[key] == true ||
            data['status'] == 'out_of_stock';
        final done = data['merchantPreparedLines']?[key] == true ||
            const ['prepared', 'completed', 'delivered']
                .contains(data['status']);
        final qty = (item['quantity'] as num?)?.toInt() ?? 1;
        final removed = item['splitUnits'] as List? ?? [];
        if (!missing) total += qty * ((item['price'] as num?)?.toInt() ?? 0);
        for (int u = 0; u < qty + removed.length; u++) {
          if (removed.contains(u)) continue;
          units.add((
            doc: doc,
            item: item,
            index: entry.key,
            unit: item['unitOrdinal'] ?? u,
            done: done,
            missing: missing
          ));
        }
      }
    }
    String origin(dynamic x) =>
        x.item['unitOrigin'] ?? '${x.doc.id}:${x.index}';
    units.sort((a, b) {
      final c = origin(a).compareTo(origin(b));
      return c != 0 ? c : a.unit.compareTo(b.unit);
    });

    final money = NumberFormat('#,##0', 'en_US');
    Widget box(Widget child,
            {Color color = Colors.white, double radius = 12}) =>
        Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                color: color,
                border: Border.all(color: teal),
                borderRadius: BorderRadius.circular(radius)),
            child: child);
    Widget label(String text,
            {Color color = Colors.black87, double size = 16}) =>
        Text(text,
            style: TextStyle(
                color: color, fontSize: size, fontWeight: FontWeight.bold));
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
            child: box(
                Column(children: [
                  Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: const Color(0xffc8f2ed),
                          borderRadius: BorderRadius.circular(9)),
                      child: Row(children: [
                        Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: label(
                                    'الزبون #${first['fulfillmentBatchId'] ?? code}',
                                    color: teal))),
                        const SizedBox(width: 6),
                        label(date, color: teal, size: 14),
                        const SizedBox(width: 4),
                        const Icon(Icons.calendar_month, color: teal, size: 18)
                      ])),
                  CashItemPager(
                      key: ValueKey(groupId),
                      ids: [for (final x in units) '${origin(x)}:${x.unit}'],
                      pending: {
                        for (final x in units)
                          if (!x.done && !x.missing) '${origin(x)}:${x.unit}'
                      },
                      builder: (_, i) {
                        final x = units[i];
                        final item = x.item;
                        final split = (item['quantity'] ?? 1) > 1 ||
                            item.containsKey('splitUnits');
                        void act(bool missing) => _requestPreparation(
                            mode: missing ? 'cash_out_of_stock' : 'cash',
                            orders: [x.doc],
                            selected: [x.doc],
                            itemName: item['name'] ?? '',
                            offerId: item['offerId'],
                            unit: split ? x.unit : null,
                            line: split ? x.index : null);
                        return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: box(Column(children: [
                              CashProduct(
                                  key: ValueKey(
                                      (origin(x), x.unit, item['offerId'])),
                                  item: item,
                                  price:
                                      money.format(item['price'] ?? 0) + ' د.ع',
                                  photo: (url) => _buildSafeImage(url,
                                      fit: BoxFit.contain)),
                              const SizedBox(height: 8),
                              if (x.done || x.missing)
                                Container(
                                    width: double.infinity,
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                        color: x.missing
                                            ? Colors.red.shade50
                                            : const Color(0xffbcf6da),
                                        borderRadius: BorderRadius.circular(8)),
                                    child: label(
                                        x.missing
                                            ? 'نفدت الكمية'
                                            : '✓ تم التجهيز',
                                        color: x.missing ? Colors.red : teal))
                              else
                                Row(children: [
                                  Expanded(
                                      child: FilledButton(
                                          style: FilledButton.styleFrom(
                                              backgroundColor: teal,
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          8))),
                                          onPressed: _preparingOrders
                                              ? null
                                              : () => act(false),
                                          child: const Text('تجهيز'))),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                              foregroundColor: Colors.red,
                                              side: const BorderSide(
                                                  color: Colors.red),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          8))),
                                          onPressed: _preparingOrders
                                              ? null
                                              : () => act(true),
                                          child: const FittedBox(
                                              child: Text('نفدت الكمية'))))
                                ])
                            ])));
                      }),
                  const Divider(height: 22),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        label('المبلغ الكلي', color: teal),
                        label('${money.format(total)} د.ع', color: teal)
                      ])
                ]),
                radius: 18)));
  }

  Widget _buildOrderPartItem(
    Map<String, dynamic> itemData,
    List<dynamic> orderDocs,
    bool isPreparedTab,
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

    final isPicked = itemData['isPicked'] == true;
    final awaitingCommit = itemData['awaitingMerchantCommit'] == true;
    final unavailable = itemData['outOfStock'] == true;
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
              Expanded(
                  child: Divider(color: Colors.grey.shade400, thickness: 1)),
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
              Expanded(
                  child: Divider(color: Colors.grey.shade400, thickness: 1)),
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
                      buildStatField(
                          "العدد", "$totalItemQuantity", Colors.orange),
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
          if (unavailable)
            const Chip(
              avatar: Icon(Icons.inventory_2_outlined, color: Colors.red),
              label: Text('نفدت الكمية', style: TextStyle(color: Colors.red)),
            )
          else if (!isPreparedTab && !isInstallmentTab) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: isPicked || _preparingOrders
                        ? null
                        : () => _requestPreparation(
                              mode: 'cash',
                              orders: orderDocs,
                              selected: orderDocs,
                              itemName: partName,
                              offerId: itemData['offerId'] is String
                                  ? itemData['offerId'] as String
                                  : null,
                            ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(isPicked
                          ? 'تم التجهيز'
                          : awaitingCommit
                              ? 'تثبيت التجهيز'
                              : 'تم التجهيز'),
                    ),
                  ),
                ),
                if (!isPicked) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _preparingOrders
                          ? null
                          : () => _requestPreparation(
                                mode: 'cash_out_of_stock',
                                orders: orderDocs,
                                selected: orderDocs,
                                itemName: partName,
                                offerId: itemData['offerId'] is String
                                    ? itemData['offerId'] as String
                                    : null,
                              ),
                      style:
                          OutlinedButton.styleFrom(foregroundColor: Colors.red),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('نفدت الكمية'),
                      ),
                    ),
                  ),
                ],
              ],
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
                      await _requestPreparation(
                        mode: 'installment',
                        orders: orderDocs,
                        selected: orderDocs,
                        itemName: partName,
                        dueDay: selectedMinutes,
                      );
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

              if (widget.isPreparedTab && _selectedSubTab == 0) {
                final phone = controller.shopSession?.phone;
                if (phone == null)
                  return const Center(child: Text('تحقق من حساب المحل'));
                return ShopTrackingList(
                    key: ValueKey(phone),
                    phone: phone,
                    orders: [
                      for (final doc in controller.incomingOrders)
                        {...doc.data(), 'orderId': doc.id}
                    ],
                    image: (source) =>
                        _buildSafeImage(source, fit: BoxFit.contain));
              }

              var displayedOrders = controller.incomingOrders.where((doc) {
                var data = doc.data();
                String status = data['status'] ?? 'pending';
                String orderType = data['orderType'] ?? 'cash';

                bool isStatusMatch = widget.isPreparedTab
                    ? (status == 'prepared' ||
                        (orderType == 'installment' &&
                            ['delivered', 'completed'].contains(status)))
                    : (status == 'pending' || status == 'accepted');
                bool isTypeMatch =
                    (_selectedSubTab == 0 && orderType != 'installment') ||
                        (_selectedSubTab == 1 && orderType == 'installment');

                final batch = data['fulfillmentBatchId'];
                final inTrackedBatch = orderType != 'installment' &&
                    batch is String &&
                    batch.isNotEmpty;
                final showTrackedOrder = const [
                  'pending',
                  'accepted',
                  'prepared',
                  'out_of_stock',
                  'delivered',
                  'completed',
                ].contains(status);
                return isTypeMatch &&
                    (inTrackedBatch ? showTrackedOrder : isStatusMatch);
              }).toList();

              Map<String, List<dynamic>> groupedOrders = {};
              for (var doc in displayedOrders) {
                var data = doc.data();
                String phone = data['customerPhone'] ??
                    data['technicianPhone'] ??
                    'unknown';
                final batch = data['fulfillmentBatchId'];
                final submission = data['cartSubmissionId'];
                final uniqueKey = batch is String && batch.isNotEmpty
                    ? 'batch:$batch'
                    : submission is String && submission.isNotEmpty
                        ? '${data['customerUid']}_$submission'
                        : (phone == 'unknown' ? doc.id : phone);

                if (!groupedOrders.containsKey(uniqueKey)) {
                  groupedOrders[uniqueKey] = [];
                }
                groupedOrders[uniqueKey]!.add(doc);
              }
              final groupedList = groupedOrders.entries.where((group) {
                if (!group.key.startsWith('batch:')) return true;
                final active = group.value.any((doc) => const [
                      'pending',
                      'accepted'
                    ].contains(doc.data()['status']));
                return widget.isPreparedTab ? !active : active;
              }).toList();

              if (groupedList.isEmpty) {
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

              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: groupedList.length,
                itemBuilder: (context, index) {
                  var group = groupedList[index];
                  final firstOrder =
                      group.value.first.data() as Map<String, dynamic>;
                  final shopPhone = (firstOrder['customerPhone'] ??
                          firstOrder['technicianPhone'] ??
                          '')
                      .toString();
                  List<dynamic> shopOrders = group.value;
                  bool isInstallmentTab = _selectedSubTab == 1;

                  if (widget.isPreparedTab && isInstallmentTab) {
                    return InstallmentScheduleScreen(
                      orderId: shopOrders.first.id,
                    );
                  }

                  var firstOrderData =
                      shopOrders.first.data() as Map<String, dynamic>;
                  String firstDocId = shopOrders.first.id.toString();
                  final batchId = firstOrderData['fulfillmentBatchId'];

                  // 🌟 توليد كود فريد مستحيل التكرار مشتق من رقم هاتف الزبون 🌟
                  String uniqueCustomerCode =
                      _generateUniqueCustomerCode(shopPhone, firstDocId);

                  if (!isInstallmentTab && !widget.isPreparedTab)
                    return _cashCard(shopOrders, uniqueCustomerCode, group.key);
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
                      : batchId is String
                          ? 'طلب الزبون'
                          : 'الزبون: #$uniqueCustomerCode';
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
                    key: ValueKey(group.key),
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
                                        if (batchId is String) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                  color: activeColor),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text('#$batchId',
                                                textDirection:
                                                    TextDirection.ltr),
                                          ),
                                        ],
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
                                final offerId = item['offerId'];
                                final lineKey =
                                    offerId is String && offerId.isNotEmpty
                                        ? 'offer:$offerId'
                                        : 'legacy:$itemIndex';
                                final marks =
                                    orderData['merchantPreparedLines'];
                                final unavailableMarks =
                                    orderData['merchantOutOfStockLines'];
                                final unavailable = unavailableMarks is Map &&
                                    unavailableMarks[lineKey] == true;
                                final wasSelected = item['isPicked'] == true;
                                final isItemPicked = isInstallmentTab
                                    ? wasSelected
                                    : !unavailable &&
                                        (const [
                                              'prepared',
                                              'delivered',
                                              'completed'
                                            ].contains(orderData['status']) ||
                                            (marks is Map &&
                                                marks[lineKey] == true));
                                if (!isInstallmentTab) {
                                  item = {
                                    ...item as Map,
                                    'isPicked': isItemPicked,
                                    'outOfStock': unavailable,
                                    'awaitingMerchantCommit':
                                        wasSelected && !isItemPicked,
                                  };
                                }
                                int qty =
                                    (item['quantity'] as num?)?.toInt() ?? 1;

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
                                  final mergeKey = (
                                    item['offerId'] ?? itemName,
                                    isItemPicked,
                                    unavailable,
                                    item['awaitingMerchantCommit'] == true,
                                  ).toString();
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
                            final List<Widget> itemsList =
                                mergedKeys.map((key) {
                              return _buildOrderPartItem(
                                mergedItems[key]!,
                                orderDocsForItems[key]!,
                                widget.isPreparedTab,
                                isInstallmentTab,
                              );
                            }).toList();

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
                                      contentPadding:
                                          const EdgeInsets.symmetric(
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
                                                key: PageStorageKey(
                                                  'merchant-pages:${group.key}:${widget.isPreparedTab}',
                                                ),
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
                                                  style:
                                                      ElevatedButton.styleFrom(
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
                                                  style:
                                                      ElevatedButton.styleFrom(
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

                                      if (!widget.isPreparedTab)
                                        _orderStatusButton(
                                            shopOrders, 'rejected'),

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
                                        if (!isInstallmentTab)
                                          _orderStatusButton(
                                              shopOrders, 'delivered'),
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
