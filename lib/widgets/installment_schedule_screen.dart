import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'dart:async'; 

class InstallmentScheduleScreen extends StatefulWidget {
  final String orderId;
  final String shopPhone;
  final String? fetchedCustomerPhone; 
  final QuerySnapshot? initialOrdersData; // 🌟 إضافة جديدة لاستقبال بيانات القطع جاهزة

  const InstallmentScheduleScreen({
    super.key,
    required this.orderId,
    required this.shopPhone,
    this.fetchedCustomerPhone,
    this.initialOrdersData, // 🌟 تمت الإضافة
  });

  @override
  State<InstallmentScheduleScreen> createState() => _InstallmentScheduleScreenState();
}

class _InstallmentScheduleScreenState extends State<InstallmentScheduleScreen> {
  late Stream<QuerySnapshot> _ordersStream;
  String? _customerPhone;
  bool _isLoadingPhone = true;

  final PageController _pageController = PageController();
  int _currentPage = 0;

 String? _currentShopPhone; 

  @override
  void initState() {
    super.initState();
    if (widget.fetchedCustomerPhone != null) {
      _customerPhone = widget.fetchedCustomerPhone;
      
      if (widget.initialOrdersData != null && widget.initialOrdersData!.docs.isNotEmpty) {
        var data = widget.initialOrdersData!.docs.first.data() as Map<String, dynamic>;
        // 🌟 التعديل هنا: قراءة الحقل باسمه الحقيقي في قاعدة البيانات shopId 🌟
        _currentShopPhone = data['shopId']; 
      }

      if (_customerPhone != null && _customerPhone!.isNotEmpty && _currentShopPhone != null) {
        _ordersStream = FirebaseFirestore.instance.collection('market_orders')
            .where('customerPhone', isEqualTo: _customerPhone)
            .where('shopId', isEqualTo: _currentShopPhone) // 🌟 البحث باستخدام shopId 🌟
            .snapshots();
        _isLoadingPhone = false; 
      } else {
        _initStream();
      }
    } else {
      _initStream();
    }
  }

  Future<void> _initStream() async {
    try {
      var doc = await FirebaseFirestore.instance.collection('market_orders').doc(widget.orderId).get();
      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;
        _customerPhone = data['customerPhone']; 
        // 🌟 التعديل هنا: قراءة الحقل باسمه الحقيقي shopId 🌟
        _currentShopPhone = data['shopId']; 
      }
      
      if (_customerPhone != null && _customerPhone!.isNotEmpty && _currentShopPhone != null) {
        _ordersStream = FirebaseFirestore.instance.collection('market_orders')
            .where('customerPhone', isEqualTo: _customerPhone)
            .where('shopId', isEqualTo: _currentShopPhone) // 🌟 البحث باستخدام shopId 🌟
            .snapshots();
      } else {
        _ordersStream = FirebaseFirestore.instance.collection('market_orders')
            .where(FieldPath.documentId, isEqualTo: widget.orderId)
            .snapshots();
      }
    } catch (e) {
      _ordersStream = FirebaseFirestore.instance.collection('market_orders')
          .where(FieldPath.documentId, isEqualTo: widget.orderId)
          .snapshots();
    }
    
    if (mounted) {
      setState(() {
        _isLoadingPhone = false;
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    try {
      await launchUrl(launchUri, mode: LaunchMode.externalApplication);
    } catch (e) {}
  }

  void _showMapOptions(BuildContext context, double lat, double lng) {
    final Uri url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    try {
      launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {}
  }

 @override
  Widget build(BuildContext context) {
    const Color headerBlue = Color(0xFF0F2C59);
    const Color goldColor = Color(0xFFC49A45);
    const Color bgColor = Color(0xFFF8F9FA);
    const Color cardColor = Color(0xFFF0F0F0);

    // حساب الارتفاع برمجياً لحل مشكلة الخط الأصفر والأسود (Overflow) بدون استخدام Expanded
    double screenHeight = MediaQuery.of(context).size.height;
    double dynamicHeight = screenHeight < 750 ? 320 : 420;

   if (_isLoadingPhone) {
      return const Material(
        color: bgColor, // تغيير الشفافية إلى لون الخلفية المريح
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(20.0), 
            child: CircularProgressIndicator(color: headerBlue)
          )
        )
      );
    }

    return Material(
      color: bgColor, // تغيير الشفافية إلى لون الخلفية المريح
     child: Directionality(
        textDirection: TextDirection.rtl,
        child: StreamBuilder<QuerySnapshot>(
        initialData: widget.initialOrdersData, // 🌟 السطر السحري الذي يعرض القطعة فوراً
        stream: _ordersStream, 
        builder: (context, snapshot) {
          // 🌟 تعديل الشرط ليتجاهل شاشة التحميل إذا كانت البيانات جاهزة
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: headerBlue)));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const SizedBox.shrink();
          }

          List<Map<String, dynamic>> allItems = [];
          Map<String, dynamic>? customerInfo;

         for (var doc in snapshot.data!.docs) {
            var data = doc.data() as Map<String, dynamic>;
            
            // 🌟 الإضافة الجذرية هنا: تجاهل أي طلب لم يتم تجهيزه بعد لمنعه من الظهور في الجدول 🌟
            if (data['status'] != 'prepared') {
              continue;
            }

            customerInfo ??= data; 
            
            List<dynamic> items = data['items'] ?? [];
            for (int i = 0; i < items.length; i++) {
              allItems.add({
                'docId': doc.id,
                'itemIndex': i,
                'itemData': items[i],
                'createdAt': data['createdAt'], 
                // قراءة المتغير بالاسم الصحيح
                'installmentDueDay': data['installmentDueDay'] ?? data['installmentDueMinutes'], 
              });
            }
          }
        // ترتيب القطع ليظهر الأحدث في الصفحة الأولى
          allItems.sort((a, b) {
            Timestamp? timeA = a['createdAt'] as Timestamp?;
            Timestamp? timeB = b['createdAt'] as Timestamp?;
            
            if (timeA == null && timeB == null) return 0;
            if (timeA == null) return 1; 
            if (timeB == null) return -1;
            
            return timeB.compareTo(timeA); // ترتيب تنازلي 
          });
          
          if (allItems.isEmpty) return const SizedBox.shrink();

          // 🌟 الحل السحري: البحث عن القطعة المطلوبة والانتقال إليها فوراً
          bool targetFound = false;
          for (int i = 0; i < allItems.length; i++) {
            if (allItems[i]['docId'] == widget.orderId) {
              _currentPage = i;
              targetFound = true;
              break;
            }
          }

          // إذا لم تكن هذه هي المرة الأولى، نستخدم القيمة الحالية لكي لا يمنعنا من التصفح لاحقاً
          if (_pageController.hasClients && !targetFound) {
            if (_currentPage >= allItems.length) {
              _currentPage = allItems.length - 1;
            }
          }

          int totalRemainingDebt = 0;
          int totalMonthlyInstallments = 0;

          for (var itemData in allItems) {
            var item = itemData['itemData'];
            int monthlyInst = int.tryParse(item['monthlyInstallment'].toString().replaceAll(',', '')) ?? 0;
            int monthsCount = int.tryParse(item['monthsCount'].toString()) ?? 1;
            List<dynamic> paidMonths = item['paidMonths'] ?? List.filled(monthsCount, false);

            int unpaidCount = 0;
            for (int i = 0; i < monthsCount; i++) {
              bool isPaid = false;
              if (i < paidMonths.length) {
                isPaid = paidMonths[i] == true;
              }
              if (!isPaid) unpaidCount++;
            }

            totalRemainingDebt += (unpaidCount * monthlyInst);
            totalMonthlyInstallments += monthlyInst;
          }

          String name = customerInfo?['customerName'] ?? 'زبون';
          String gov = customerInfo?['governorate'] ?? '';
          String district = customerInfo?['district'] ?? '';
          String subDistrict = customerInfo?['subDistrict'] ?? '';
          String address = "$gov، $district ${subDistrict.isNotEmpty ? '، $subDistrict' : ''}";
          double? lat = customerInfo?['latitude']?.toDouble();
          double? lng = customerInfo?['longitude']?.toDouble();

          return Container(
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 5))],
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
                  decoration: const BoxDecoration(
                    color: headerBlue,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Column(
                    children: [
                      Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                      const SizedBox(height: 5),
                      Text(address, style: const TextStyle(fontSize: 14, color: Colors.white70)),
                      const SizedBox(height: 15),
                      Container(height: 2, width: double.infinity, color: goldColor),
                    ],
                  ),
                ),

SizedBox(
                  height: dynamicHeight,
                 child: PageView.builder(
                    controller: PageController(initialPage: _currentPage), // 🌟 يفتح على القطعة المطلوبة مباشرة
                    itemCount: allItems.length,
                    onPageChanged: (index) {
                      setState(() {
                        _currentPage = index;
                      });
                    },
                    itemBuilder: (context, index) {
                      var currentItemData = allItems[index];
                      String docId = currentItemData['docId'];
                      int itemIndex = currentItemData['itemIndex'];
                      var item = currentItemData['itemData'];
                      var createdAt = currentItemData['createdAt'];
                      var installmentDueDay = currentItemData['installmentDueDay'];

                      String partName = item['name'] ?? 'قطعة';
                      int qty = (item['quantity'] as num?)?.toInt() ?? 1;
                      int price = (item['price'] as num?)?.toInt() ?? 0;
                      int totalPrice = price * qty;
                      int monthlyInst = int.tryParse(item['monthlyInstallment'].toString().replaceAll(',', '')) ?? 0;
                      int monthsCount = int.tryParse(item['monthsCount'].toString()) ?? 1;

                      List<dynamic> paidMonths = item['paidMonths'] ?? List.filled(monthsCount, false);
                      List<dynamic> paymentDates = item['paymentDates'] ?? List.filled(monthsCount, "");
                      
                      int paidCount = paidMonths.where((isPaid) => isPaid == true).length;

                      String orderDate = "";
                      if (createdAt != null) {
                        try {
                          Timestamp timestamp = createdAt as Timestamp;
                          DateTime date = timestamp.toDate();
                          String formattedTime = DateFormat('yyyy/MM/dd  -  hh:mm').format(date);
                          String amPm = DateFormat('a').format(date) == 'AM' ? 'صباحاً' : 'مساءً';
                          orderDate = "$formattedTime $amPm";
                        } catch (e) {
                          orderDate = "";
                        }
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 15.0), 
                        child: Column(
                          children: [
                            _buildDisplayField("نوع الهاتف", partName, cardColor),
                            if (orderDate.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0, bottom: 4.0),
                                child: Text(
                                  "تاريخ الموافقة: $orderDate",
                                  style: const TextStyle(
                                    fontSize: 12, 
                                    color: Colors.black54, 
                                    fontWeight: FontWeight.bold
                                  ),
                                  textDirection: TextDirection.rtl,
                                ),
                              ),
                            const SizedBox(height: 15),
                            Row(
                              children: [
                                Expanded(child: _buildInfoSquare("سعر السلعه\nبالاقساط", NumberFormat('#,###').format(totalPrice), cardColor)),
                                const SizedBox(width: 5),
                                Expanded(child: _buildInfoSquare("القسط الشهري\n\$", NumberFormat('#,###').format(monthlyInst), cardColor)),
                                const SizedBox(width: 5),
                                Expanded(child: _buildInfoSquare("عدد الاشهر\nالمسدده", "$paidCount / $monthsCount", cardColor)),
                              ],
                            ),
                            const SizedBox(height: 20),
                            
                            Expanded(
                              child: ListView.builder(
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                physics: const BouncingScrollPhysics(),
                                itemCount: monthsCount,
                                itemBuilder: (context, mIndex) {
                                  bool isPaid = false;
                                  if (mIndex < paidMonths.length) {
                                    isPaid = paidMonths[mIndex] ?? false;
                                  }
                                  return MonthInstallmentItem(
                                    index: mIndex, 
                                    monthlyInst: monthlyInst,
                                    initialIsPaid: isPaid,
                                    docId: docId, 
                                    paidMonths: paidMonths,
                                    paymentDates: paymentDates,
                                    monthsCount: monthsCount,
                                    itemIndex: itemIndex, 
                                    createdAt: createdAt, 
                                    installmentDueDay: installmentDueDay,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                
                if (allItems.length > 1) 
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0, bottom: 4.0),
                    child: Text(
                      "${_currentPage + 1} / ${allItems.length}",
                      style: const TextStyle(
                        fontSize: 14, 
                        fontWeight: FontWeight.bold,
                        color: Colors.black54, 
                      ),
                      textDirection: TextDirection.ltr, 
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.all(15.0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildInfoSquare(
                              "مجموع الدين المتبقي", 
                              NumberFormat('#,###').format(totalRemainingDebt), 
                              Colors.red.shade50
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildInfoSquare(
                              "مجموع الأقساط شهرياً", 
                              NumberFormat('#,###').format(totalMonthlyInstallments), 
                              Colors.blue.shade50
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15), 
                      
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: _buttonStyle(goldColor),
                              onPressed: () => _makePhoneCall(widget.shopPhone),
                              child: const Text("اتصال", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                            ),
                          ),
                          if (lat != null && lng != null) ...[
                            const SizedBox(width: 15),
                            Expanded(
                              child: ElevatedButton(
                                style: _buttonStyle(goldColor),
                                onPressed: () => _showMapOptions(context, lat, lng),
                                child: const Text("الموقع", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: _buttonStyle(Colors.red.shade600),
                          onPressed: () {
                            Get.defaultDialog(
                              title: "حذف عقد الأقساط",
                              titleStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                              middleText: "هل أنت متأكد من حذف هذا العقد الخاص بالقطعة الحالية بالكامل؟",
                              textConfirm: "حذف", textCancel: "إلغاء",
                              confirmTextColor: Colors.white, buttonColor: Colors.red,
                             onConfirm: () async {
                                Get.back();
                                try { 
                                  String docToDelete = allItems[_currentPage]['docId'];
                                  
                                  // 🌟 1. مسح جميع الإشعارات المرتبطة بهذا العقد قبل حذفه 🌟
                                  var notifs = await FirebaseFirestore.instance
                                      .collection('company_notifications')
                                      .where('orderId', isEqualTo: docToDelete)
                                      .get();
                                  for (var doc in notifs.docs) {
                                    await doc.reference.delete();
                                  }

                                  // 🌟 2. حذف العقد نفسه من قاعدة البيانات 🌟
                                  await FirebaseFirestore.instance.collection('market_orders').doc(docToDelete).delete(); 
                                } catch (e) {}
                              },
                            );
                          },
                          child: const Text("حذف العقد", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ));
  }

  Widget _buildDisplayField(String label, String value, Color bgColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0), 
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8), 
            padding: const EdgeInsets.only(top: 14, bottom: 10, left: 10, right: 10), 
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20), 
              border: Border.all(color: Colors.grey.shade300),
            ),
            alignment: Alignment.center,
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black87)),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                color: const Color(0xFFF8F9FA),
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black54),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoSquare(String label, String value, Color bgColor) {
    return Stack(
      clipBehavior: Clip.none, 
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8), 
          padding: const EdgeInsets.only(top: 12, bottom: 8, left: 2, right: 2), 
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4), 
              color: const Color(0xFFF8F9FA), 
              child: Text(
                label.replaceAll('\n', ' '), 
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black54),
              ),
            ),
          ),
        ),
      ],
    );
  }

  ButtonStyle _buttonStyle(Color color) {
    return ElevatedButton.styleFrom(
      backgroundColor: color,
      padding: const EdgeInsets.symmetric(vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
    );
  }
}

class MonthInstallmentItem extends StatefulWidget {
  final int index;
  final int monthlyInst;
  final bool initialIsPaid;
  final String docId; 
  final List<dynamic> paidMonths;
  final List<dynamic> paymentDates; 
  final int monthsCount;
  final int itemIndex; 
  final dynamic createdAt; 
  final dynamic installmentDueDay; 

  const MonthInstallmentItem({
    super.key,
    required this.index,
    required this.monthlyInst,
    required this.initialIsPaid,
    required this.docId, 
    required this.paidMonths,
    required this.paymentDates, 
    required this.monthsCount,
    required this.itemIndex, 
    this.createdAt,
    this.installmentDueDay,
  });

  @override
  State<MonthInstallmentItem> createState() => _MonthInstallmentItemState();
}

class _MonthInstallmentItemState extends State<MonthInstallmentItem> {
  late bool isPaid;
  late String paymentDateStr; 
  bool isOverdue = false; 
  String dueDateStr = ""; 
  Timer? _liveTimer; 

  @override
  void initState() {
    super.initState();
    isPaid = widget.initialIsPaid;
    paymentDateStr = (widget.index < widget.paymentDates.length)
        ? (widget.paymentDates[widget.index]?.toString() ?? "")
        : "";
    _calculateDueDate();
    _startLiveTimer(); 
  }

  @override
  void didUpdateWidget(covariant MonthInstallmentItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIsPaid != widget.initialIsPaid) {
      isPaid = widget.initialIsPaid;
    }
    String newDateStr = (widget.index < widget.paymentDates.length)
        ? (widget.paymentDates[widget.index]?.toString() ?? "")
        : "";
    if (paymentDateStr != newDateStr) {
      paymentDateStr = newDateStr;
    }
    _calculateDueDate(); 
    _startLiveTimer();
  }

  @override
  void dispose() {
    _liveTimer?.cancel(); 
    super.dispose();
  }

  void _startLiveTimer() {
    _liveTimer?.cancel();
    if (!isPaid && !isOverdue) {
      _liveTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        bool wasOverdue = isOverdue;
        _calculateDueDate();
        
        if (isOverdue != wasOverdue) {
          setState(() {});
          if (isOverdue) timer.cancel();
        }
      });
    }
  }

  void _calculateDueDate() {
    isOverdue = false;
    dueDateStr = "";
    
    if (widget.createdAt != null && !isPaid) {
      try {
        DateTime startDate = (widget.createdAt as Timestamp).toDate();
        int firstInstMinutes = int.tryParse(widget.installmentDueDay?.toString() ?? '') ?? 1; 
        int totalMinutesToAdd = firstInstMinutes + (widget.index * 5);
        
        DateTime dueDate = startDate.add(Duration(minutes: totalMinutesToAdd));
        dueDateStr = DateFormat('yyyy/MM/dd - hh:mm a').format(dueDate);
        
        DateTime now = DateTime.now();
        if (now.isAfter(dueDate)) {
          isOverdue = true;
        }
      } catch (e) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500), 
      margin: const EdgeInsets.only(bottom: 10, left: 0, right: 0),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: isPaid ? Colors.green.shade50 : (isOverdue ? Colors.red.shade50 : Colors.white), 
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isPaid ? Colors.green.shade300 : (isOverdue ? Colors.red.shade300 : Colors.grey.shade300)
        ), 
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Row(
        children: [
          Text("${widget.index + 1}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "دفعة الشهر ${widget.index + 1} - المبلغ ${NumberFormat('#,###').format(widget.monthlyInst)}",
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                
                if (isPaid && paymentDateStr.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      "تاريخ التسديد: $paymentDateStr",
                      style: TextStyle(
                        fontSize: 11, 
                        color: Colors.green.shade700, 
                        fontWeight: FontWeight.bold
                      ),
                    ),
                  ),
                
                if (!isPaid && dueDateStr.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      isOverdue ? "تأخر السداد (تاريخ الاستحقاق: $dueDateStr)" : "تاريخ الاستحقاق: $dueDateStr",
                      style: TextStyle(
                        fontSize: 11, 
                        color: isOverdue ? Colors.red.shade700 : Colors.black54, 
                        fontWeight: FontWeight.bold
                      ),
                    ),
                  ),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              Future<void> updateStatus(bool newStatus) async {
                String currentDateStr = "";
                if (newStatus) {
                  DateTime now = DateTime.now();
                  String formattedTime = DateFormat('yyyy/MM/dd  -  hh:mm').format(now);
                  String amPm = DateFormat('a').format(now) == 'AM' ? 'ص' : 'م';
                  currentDateStr = "$formattedTime $amPm";
                }

                setState(() { 
                  isPaid = newStatus; 
                  paymentDateStr = currentDateStr; 
                  _calculateDueDate();
                  _startLiveTimer();
                });
                
                try {
                  DocumentReference docRef = FirebaseFirestore.instance.collection('market_orders').doc(widget.docId);
                  
                  await FirebaseFirestore.instance.runTransaction((transaction) async {
                    DocumentSnapshot snapshot = await transaction.get(docRef);
                    if (!snapshot.exists) return;

                    List<dynamic> items = List.from(snapshot.get('items') ?? []);
                    
                    if (widget.itemIndex < items.length) {
                      Map<String, dynamic> currentItem = Map<String, dynamic>.from(items[widget.itemIndex]);
                      
                      List<dynamic> updatedMonths = List.from(currentItem['paidMonths'] ?? widget.paidMonths);
                      while (updatedMonths.length < widget.monthsCount) { updatedMonths.add(false); }
                      updatedMonths[widget.index] = newStatus; 
                      
                      List<dynamic> updatedDates = List.from(currentItem['paymentDates'] ?? widget.paymentDates);
                      while (updatedDates.length < widget.monthsCount) { updatedDates.add(""); }
                      updatedDates[widget.index] = currentDateStr; 

                      currentItem['paidMonths'] = updatedMonths;
                      currentItem['paymentDates'] = updatedDates;
                      items[widget.itemIndex] = currentItem;
                      
                      transaction.update(docRef, {'items': items});
                    }
                  });

                // 🌟 مسح إشعار الشهر المسدد فقط بمجرد التسديد 🌟
                  if (newStatus == true) {
                    try {
                      // 1. جلب كافة إشعارات هذا الطلب لتخطي قيود الفايربيس
                      var notifs = await FirebaseFirestore.instance
                          .collection('company_notifications')
                          .where('orderId', isEqualTo: widget.docId) 
                          .get();
                          
                      // 2. الفلترة الذكية داخل التطبيق
                      for (var doc in notifs.docs) {
                        var data = doc.data();
                        
                        // التأكد من أن الإشعار من نوع تأخر تسديد وأنه يحتوي على نص
                        if (data['type'] == 'overdue_installment' && data['body'] != null) {
                          String bodyText = data['body'].toString();
                          
                          // استخدام نمط بحث دقيق يتأكد من وجود "قسط الشهر X" (حيث X هو رقم الشهر الحالي)
                          // الرمز (?!\d) يمنع تداخل الأرقام المتشابهة (مثل مسح الشهر 1 عند تسديد الشهر 10)
                          RegExp regExp = RegExp(r'قسط الشهر ' + '${widget.index + 1}' + r'(?!\d)');
                          
                          // إذا وجد تطابقاً لرقم الشهر داخل النص، يقوم بمسح هذا الإشعار فقط
                          if (regExp.hasMatch(bodyText)) {
                            await doc.reference.delete(); 
                          }
                        }
                      }
                    } catch (e) {
                      debugPrint("خطأ في مسح إشعار الشهر: $e");
                    }
                  }

                } catch (e) {
                  setState(() { 
                    isPaid = !newStatus; 
                    _calculateDueDate();
                    _startLiveTimer();
                  });
                }
              }

              if (isPaid) {
                Get.defaultDialog(
                  title: "إلغاء التسديد",
                  titleStyle: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                  middleText: "هل أنت متأكد من إلغاء تسديد هذا الشهر؟",
                  textConfirm: "نعم، إلغاء",
                  textCancel: "تراجع",
                  confirmTextColor: Colors.white,
                  buttonColor: Colors.red,
                  onConfirm: () async {
                    Get.back();
                    await updateStatus(false);
                  },
                );
              } else {
                await updateStatus(true);
              }
            },
            child: Row(
              children: [
                Icon(
                  isPaid ? Icons.check_box : Icons.check_box_outline_blank,
                  color: isPaid ? Colors.green : Colors.grey,
                  size: 28,
                ),
                const SizedBox(width: 5),
                const Text("تسديد", style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}