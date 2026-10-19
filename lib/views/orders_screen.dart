import 'package:appliances_store_app/tools_components/tools_tab_widget.dart';

import '../widgets/trader_notifications_sheet.dart';
import '../widgets/animated_invoice_widget.dart';
import '../widgets/shop_avatar_widget.dart';
import 'package:flutter/rendering.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/trader_orders_tab_widget.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:get/get.dart';
import '../controller/orders_controller.dart';
import 'shop_profile_screen.dart';
import '../controller/trader_orders_controller.dart';
import '../widgets/delivery_widget.dart';
import '../controller/delivery_controller.dart';import '../main.dart'; 
class OrdersScreen extends StatefulWidget {
  final int initialTab;
  const OrdersScreen({super.key, this.initialTab = 0});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with TickerProviderStateMixin {
  final OrdersController controller = Get.put(OrdersController());
  final DeliveryController deliveryCtrl = Get.put(DeliveryController());
  // 🌟 إضافة المتحكم هنا ليكون جاهزاً دائماً لزر الجرس
  final TraderOrdersController traderCtrl = Get.put(TraderOrdersController());
  
  DateTime _lastSeenTime = DateTime.fromMillisecondsSinceEpoch(0);
  // --- متغيرات نداء الاستغاثة والتقييمات ---
  late AnimationController _blinkController;
  late Animation<Color?> _blinkColor;
 
  
 
StreamSubscription<QuerySnapshot>? _companyNotifSubscription;
  List<Map<String, dynamic>> _latestCompanyNotifs = [];
  int _unreadCompanyNotifsCount = 0;
 

 @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _blinkColor = ColorTween(begin: Colors.red, end: Colors.green).animate(_blinkController);
    
    // 🌟 قراءة آخر وقت تم فيه فتح الجرس لكي نتجاهل الإشعارات القديمة
    SharedPreferences.getInstance().then((prefs) {
      String? lastTime = prefs.getString('last_seen_notifications_time');
      if (lastTime != null) {
        _lastSeenTime = DateTime.parse(lastTime);
      }
      
      // تشغيل الاستماع بعد جلب الوقت من الذاكرة
     
       
       _listenToCompanyNotifications();
    });
  }

 
void _listenToCompanyNotifications() {
    _companyNotifSubscription = FirebaseFirestore.instance
        .collection('company_notifications')
        .where('shopPhone', isEqualTo: controller.shopPhone)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen((snapshot) {
      
      int newUnread = 0;
      List<Map<String, dynamic>> tempList = [];

      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          var data = change.doc.data() as Map<String, dynamic>;
          Timestamp? createdAt = data['createdAt'] as Timestamp?;
          
          if (createdAt != null && createdAt.toDate().isAfter(_lastSeenTime)) {
            newUnread++;
            if (!_blinkController.isAnimating) _blinkController.repeat(reverse: true);
            
            if (data['partName'] != null) {
              _showOutOfStockBanner(data['partName']);
            }
          }
        }
      }

   for (var doc in snapshot.docs) {
        tempList.add(doc.data() as Map<String, dynamic>);
      }

      if (mounted) {
        setState(() {
          _latestCompanyNotifs = tempList;
          _unreadCompanyNotifsCount += newUnread;
        });
      }
    });
  }

  void _showOutOfStockBanner(String partName) {
    Get.snackbar(
      'نفاد الكمية ⚠️',
      'القطعة ($partName) نفذت بالكامل من مخزنك!',
      snackPosition: SnackPosition.TOP,
      backgroundColor: Colors.red.shade800,
      colorText: Colors.white,
      icon: const Icon(Icons.error_outline, color: Colors.white, size: 30),
      duration: const Duration(seconds: 6),
      margin: const EdgeInsets.all(12),
    );
  }


  Widget _buildInfoRow(IconData icon, String label, String value, {Color color = Colors.black87, bool isPhone = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black54)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color),
              textDirection: isPhone ? TextDirection.ltr : TextDirection.rtl,
              textAlign: isPhone ? TextAlign.left : TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
  
  @override
  void dispose() {
    _blinkController.dispose();
    _companyNotifSubscription?.cancel();
    super.dispose();
  }

  Widget _buildShopAvatar(String? imageString, String name) {
    Widget avatarContent;
    if (imageString == null || imageString.trim().isEmpty) {
      avatarContent = const Icon(Icons.person, color: Colors.grey, size: 25);
    } else if (imageString.trim().startsWith('http')) {
      avatarContent = CachedNetworkImage(
        imageUrl: imageString.trim(),
        fit: BoxFit.cover,
        placeholder: (context, url) => const Padding(
          padding: EdgeInsets.all(12.0),
          child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2),
        ),
        errorWidget: (context, url, error) => const Icon(Icons.person, color: Colors.grey),
      );
    } else {
      try {
        String cleanBase64 = imageString.trim().replaceAll(RegExp(r'[^a-zA-Z0-9+/=]'), '');
        int pad = cleanBase64.length % 4;
        if (pad > 0) cleanBase64 += '=' * (4 - pad);
        avatarContent = Image.memory(base64Decode(cleanBase64), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.error, color: Colors.red));
      } catch (e) { 
        avatarContent = const Icon(Icons.error, color: Colors.red); 
      }
    }
    
    return GestureDetector(
      onTap: () {
       Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ShopProfileScreen(
              shopData: controller.shopData, 
            ),
          ),
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 50, height: 50, 
        decoration: BoxDecoration(
          shape: BoxShape.circle, 
          color: Colors.white,
          border: Border.all(color: Colors.white, width: 1.5), 
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))], 
        ), 
        clipBehavior: Clip.hardEdge, 
        child: avatarContent
      ),
    );
  }

 @override
  Widget build(BuildContext context) {
int totalUnread = _unreadCompanyNotifsCount;  bool hasNewNotifications = totalUnread > 0;
  String merchantType = controller.shopData['merchantType'] ?? 'هواتف';
   bool isPhones = merchantType.contains('هواتف'); 
   return DefaultTabController(
      length: isPhones ? 4 : 3, initialIndex: widget.initialTab, // ✅ ربط التبويب القادم من الإشعار 
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F7),

     appBar: AppBar(
          backgroundColor: const Color(0xFF0083B0),
          titleSpacing: 0,
          centerTitle: true, 
          elevation: 0,
          
          // 1. منطقة اليمين (البروفايل)
          leadingWidth: 70,
          leading: Padding(
            padding: const EdgeInsets.only(right: 15.0, top: 4.0, bottom: 4.0),
            child: ShopAvatarWidget(controller: controller),
          ),
          
          // 2. منطقة الوسط (السويتش والمثلث)
          title: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
             DeliveryWidgets.buildDeliverySwitch(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(Icons.arrow_drop_down, color: Colors.white, size: 30),
                onPressed: () {
                  DeliveryWidgets.showRegionAdjustmentDialog();
                },
              ),
            ],
          ),
          
          // 3. منطقة اليسار (الإشعارات والفاتورة)
          actions: [
            // --- زر الجرس مبني وموسط بشكل مستقل ---
            Center(
              child: AnimatedBuilder(
                animation: _blinkColor,
                builder: (context, child) {
                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                     IconButton(
                        icon: Icon(Icons.notifications_active, color: hasNewNotifications ? _blinkColor.value : Colors.white70, size: 28),
                        onPressed: () {
                          // 🌟 استبدال Get.find بـ traderCtrl المباشر
                          if (totalUnread > 0 || _latestCompanyNotifs.isNotEmpty || traderCtrl.incomingOrders.isNotEmpty) {
                            showTraderNotificationsBottomSheet(
                              context: context,
                              unreadCompanyNotifsCount: _unreadCompanyNotifsCount,
                              latestCompanyNotifs: _latestCompanyNotifs,
                              onSeen: () async {
                                _lastSeenTime = DateTime.now();
                                SharedPreferences prefs = await SharedPreferences.getInstance();
                                await prefs.setString('last_seen_notifications_time', _lastSeenTime.toIso8601String());
                                
                                // 🌟 التعديل الحاسم: التأكد من أن setState يعمل بعد انتهاء دورة البناء
                                if (mounted) {
                                  Future.microtask(() {
                                    setState(() {
                                      _unreadCompanyNotifsCount = 0;
                                      _blinkController.stop();
                                      _blinkController.reset();
                                    });
                                  });
                                }
                              },
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("لا توجد إشعارات حالياً.")));
                          }
                        },
                      ),
                      if (totalUnread > 0)
                        Positioned(
                          top: 4,
                          right: 8,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFF0083B0), width: 1.5),
                              ),
                              child: Text(
                                totalUnread > 9 ? '9+' : totalUnread.toString(),
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white, height: 1),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }
              ),
            ),
            
            const SizedBox(width: 4),

            // --- الفاتورة مبنية وموسطة بشكل مستقل ---
           Center(
              child: Obx(() {
                if (controller.isLoading.value) return const SizedBox(); 
                int dues = (controller.shopData['commissionDues'] as num?)?.toInt() ?? 0;
                int limit = (controller.shopData['creditLimit'] as num?)?.toInt() ?? 50000;
                return AnimatedInvoiceWidget(currentDues: dues, creditLimit: limit);
              }),
            ),
            
            const SizedBox(width: 12), // مسافة أمان لضبط الشكل العام من حافة اليسار
          ],
     bottom: TabBar( 
            isScrollable: false, // 🌟 1. إيقاف السحب لكي تتوزع التبويبات وتنتشر على كامل عرض الشاشة
            labelPadding: EdgeInsets.zero, // 🌟 2. تصفير المسافات الجانبية بالكامل حتى لا تُقص الكلمات
            labelColor: Colors.white, 
            unselectedLabelColor: Colors.white60, 
            indicatorColor: Colors.orange, 
            indicatorWeight: 4,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5), // 🌟 3. تصغير الخط ليتناسب مع التقسيم الجديد
        tabs: [
              const Tab(
                text: "أجهزة", 
                icon: Icon(Icons.devices_other), 
              ),
              if (isPhones) 
                const Tab(
                  text: "اكسسوارات",
                  icon: Icon(Icons.headphones),
                ),
            Tab(
                text: "طلبات التجهيز",
                icon: Obx(() {
                  // 🌟 إزالة Get.put والاعتماد على traderCtrl المعرف في الأعلى
                  return SmartBadge(
                    count: traderCtrl.preparationOrdersCount,
                    tabIndex: isPhones ? 2 : 1, 
                    icon: Icons.build_circle,
                    isLoading: traderCtrl.isLoading.value, 
                  );
                }),
              ),
              const Tab(
                text: "تم التجهيز",
                icon: Icon(Icons.check_circle),
              ),
            ],
          ),
        ),
        
        body: SafeArea(
          bottom: true, 
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
             Obx(() {
                if (controller.isLoading.value) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0)));
                }
                int currentDues = (controller.shopData['commissionDues'] as num?)?.toInt() ?? 0;
                int creditLimit = (controller.shopData['creditLimit'] as num?)?.toInt() ?? 50000;
                bool isLimitExceeded = currentDues >= creditLimit;

return TabBarView(
                  children: [
                    // الشاشة الأولى: الأجهزة لجميع الأقسام
                    isLimitExceeded 
                        ? _buildLimitExceededMessage() 
                        : const ToolsTabWidget(category: 'الأجهزة '), 
                        
                    if (isPhones)
                      isLimitExceeded
                          ? _buildLimitExceededMessage() 
                          : const ToolsTabWidget(category: 'اكسسوارات'), 
                        
                    // الشاشة الثالثة: طلبات التجهيز
                    TraderOrdersTabWidget(isPreparedTab: false), 
                    
                    // الشاشة الرابعة: تم التجهيز
                    TraderOrdersTabWidget(isPreparedTab: true), 
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
  

 
  
  Widget _buildLimitExceededMessage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.block, color: Colors.red, size: 80),
          SizedBox(height: 16),
          Text(
            "تم إيقاف استلام الطلبات الجديدة",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red),
          ),
          SizedBox(height: 8),
          Text(
            "يرجى تسديد الفاتورة المستحقة لإعادة تفعيل حسابك",
            style: TextStyle(fontSize: 14, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}


class SmartBadge extends StatefulWidget {
  final int count;
  final int tabIndex;
  final IconData icon;
  final bool isLoading; 

  const SmartBadge({super.key, required this.count, required this.tabIndex, required this.icon, this.isLoading = false});
  @override State<SmartBadge> createState() => _SmartBadgeState();
}

class _SmartBadgeState extends State<SmartBadge> {
  int _seenCount = 0;
  TabController? _tabController;
  bool _isSharedPrefsLoaded = false; // للتأكد من قراءة الذاكرة المحلية أولاً

  @override void initState() { super.initState(); _loadData(); }
  
  Future<void> _loadData() async { 
    final prefs = await SharedPreferences.getInstance(); 
    if (mounted) {
      setState(() { 
        _seenCount = prefs.getInt('tab_${widget.tabIndex}_seen') ?? 0; 
        _isSharedPrefsLoaded = true;
      }); 
    } 
  }
  
  Future<void> _saveData(int val) async { 
    final prefs = await SharedPreferences.getInstance(); 
    await prefs.setInt('tab_${widget.tabIndex}_seen', val); 
  }

  @override void didChangeDependencies() {
    super.didChangeDependencies();
    _tabController = DefaultTabController.of(context);
    _tabController?.removeListener(_handleTabChange);
    _tabController?.addListener(_handleTabChange);
    _checkActive();
  }

  @override void didUpdateWidget(SmartBadge oldWidget) { 
    super.didUpdateWidget(oldWidget); 
    if (!widget.isLoading) _checkActive(); 
  }
  
  void _handleTabChange() { _checkActive(); }
  
  void _checkActive() {
    if (_tabController != null && _tabController!.index == widget.tabIndex && !widget.isLoading && _isSharedPrefsLoaded) {
      if (_seenCount != widget.count) { 
        _seenCount = widget.count; 
        _saveData(widget.count); 
        if (mounted) setState(() {}); 
      }
    }
  }
  
  @override void dispose() { _tabController?.removeListener(_handleTabChange); super.dispose(); }

  @override Widget build(BuildContext context) {
    // حماية: إذا كانت البيانات لم تُجلب بعد من فايرستور أو الذاكرة لم تُقرأ، لا تحسب ولا تعرض أي إشعار
    if (widget.isLoading || !_isSharedPrefsLoaded) return Badge(isLabelVisible: false, child: Icon(widget.icon));
    
    int unread = widget.count - _seenCount;
    if (unread < 0) { 
      // يتم التحديث السلبي فقط بعد التأكد التام من استقرار تحميل البيانات الحقيقية
      _seenCount = widget.count; 
      _saveData(widget.count); 
      unread = 0; 
    }

    return Badge(
      isLabelVisible: unread > 0,
      label: Text(
        unread > 9 ? '9+' : unread.toString(), 
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)
      ),
      backgroundColor: Colors.red,
      child: Icon(widget.icon),
    );
 
  }
} // 