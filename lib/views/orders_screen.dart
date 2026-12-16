import 'package:appliances_store_app/tools_components/tools_tab_widget.dart';
import '../widgets/trader_notifications_sheet.dart';
import '../widgets/animated_invoice_widget.dart';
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
import 'package:firebase_auth/firebase_auth.dart';
import '../controller/orders_controller.dart';
import 'shop_profile_screen.dart';
import '../controller/trader_orders_controller.dart';
import '../main.dart' show LoginScreen;

class OrdersScreen extends StatefulWidget {
  final int initialTab;
  const OrdersScreen({super.key, this.initialTab = 0});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with TickerProviderStateMixin {
  final OrdersController controller = Get.isRegistered<OrdersController>()
      ? Get.find<OrdersController>()
      : Get.put(OrdersController(), permanent: true);

  final TraderOrdersController traderCtrl = Get.isRegistered<TraderOrdersController>()
      ? Get.find<TraderOrdersController>()
      : Get.put(TraderOrdersController(), permanent: true);

  DateTime _lastSeenTime = DateTime.fromMillisecondsSinceEpoch(0);
  late AnimationController _blinkController;
  late Animation<Color?> _blinkColor;

  StreamSubscription? _companyNotifSubscription;
  List _latestCompanyNotifs = [];
  int _unreadCompanyNotifsCount = 0;
  bool _isScreenReady = false;

  @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _blinkColor = ColorTween(begin: Colors.red, end: Colors.green).animate(_blinkController);
    
    _prepareScreenData();
  }

  Future<void> _prepareScreenData() async {
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }

      final prefs = await SharedPreferences.getInstance();
      String? lastTime = prefs.getString('last_seen_notifications_time');
      if (lastTime != null) {
        _lastSeenTime = DateTime.parse(lastTime);
      }
      
      String rawPhone = prefs.getString('shop_phone') ?? controller.shopPhone;
      String cleanPhone = rawPhone.replaceAll(RegExp(r'[^\d]'), '');
      if (cleanPhone.startsWith('964')) cleanPhone = '0${cleanPhone.substring(3)}';
      if (cleanPhone.startsWith('00964')) cleanPhone = '0${cleanPhone.substring(5)}';

      if (cleanPhone.isNotEmpty) {
        controller.shopPhone = cleanPhone;
        await controller.fetchShopData();
        controller.listenToBanStatus();
        _listenToCompanyNotifications(cleanPhone);
      }
    } catch (e) {
      debugPrint("خطأ في تجهيز الشاشة: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isScreenReady = true;
        });
      }
    }
  }

  void _listenToCompanyNotifications(String phoneToListen) {
    _companyNotifSubscription?.cancel();
    _companyNotifSubscription = FirebaseFirestore.instance
        .collection('company_notifications')
        .where('shopPhone', isEqualTo: phoneToListen)
        .snapshots()
        .listen((snapshot) {
      
      int newUnread = 0;
      List tempList = [];

      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          Map data = change.doc.data() as Map;
          Timestamp? createdAt = data['createdAt'] as Timestamp?;
          
          if (createdAt != null && createdAt.toDate().isAfter(_lastSeenTime)) {
            newUnread++;
            if (!_blinkController.isAnimating) _blinkController.repeat(reverse: true);
            
            if (data['partName'] != null) {
              _showOutOfStockBanner(data['partName'].toString());
            }
          }
        }
      }

      var sortedDocs = snapshot.docs.toList();
      sortedDocs.sort((a, b) {
        Map dA = a.data() as Map;
        Map dB = b.data() as Map;
        Timestamp? tA = dA['createdAt'] as Timestamp?;
        Timestamp? tB = dB['createdAt'] as Timestamp?;
        if (tA == null && tB == null) return 0;
        if (tA == null) return 1;
        if (tB == null) return -1;
        return tB.compareTo(tA);
      });

      for (var doc in sortedDocs) {
        tempList.add(doc.data());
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

  @override
  void dispose() {
    _blinkController.dispose();
    _companyNotifSubscription?.cancel();
    super.dispose();
  }

  // 🌟 بناء زر البروفايل (الصورة الشخصية) بشكل مباشر وسريع الاستجابة للمس
  Widget _buildClickableAvatar() {
    String imageString = controller.shopData['ownerImageUrl']?.toString() ?? 
                         controller.shopData['shopImageUrl']?.toString() ?? '';
    
    Widget avatarContent;
    if (imageString.trim().isEmpty) {
      avatarContent = const Icon(Icons.person, color: Colors.grey, size: 26);
    } else if (imageString.trim().startsWith('http')) {
      avatarContent = CachedNetworkImage(
        imageUrl: imageString.trim(),
        fit: BoxFit.cover,
        placeholder: (context, url) => const Padding(
          padding: EdgeInsets.all(10.0),
          child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2),
        ),
        errorWidget: (context, url, error) => const Icon(Icons.person, color: Colors.grey),
      );
    } else {
      try {
        String cleanBase64 = imageString.trim().replaceAll(RegExp(r'[^a-zA-Z0-9+/=]'), '');
        int pad = cleanBase64.length % 4;
        if (pad > 0) cleanBase64 += '=' * (4 - pad);
        avatarContent = Image.memory(
          base64Decode(cleanBase64),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.person, color: Colors.grey),
        );
      } catch (e) { 
        avatarContent = const Icon(Icons.person, color: Colors.grey); 
      }
    }
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          // 🌟 فتح صفحة البروفايل فوراً مع تمرير نسخة صريحة من بيانات الحساب
          Get.to(() => ShopProfileScreen(
            shopData: Map<String, dynamic>.from(controller.shopData),
          ));
        },
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
          ),
          clipBehavior: Clip.hardEdge,
          child: avatarContent,
        ),
      ),
    );
  }

  // 🌟 شارة الفاتورة المدمجة للشريط العلوي (تمنع تجميد أزرار الـ AppBar)
  Widget _buildCompactInvoiceBadge(int currentDues, int creditLimit) {
    bool isLimitExceeded = currentDues >= creditLimit;
    String formattedDues = NumberFormat('#,###').format(currentDues);
    Color mainColor = isLimitExceeded ? Colors.red.shade700 : const Color(0xFF0083B0);
    Color bgColor = isLimitExceeded ? Colors.red.shade50 : Colors.white;

    return GestureDetector(
      onTap: () {
        Get.to(() => ShopProfileScreen(
          shopData: Map<String, dynamic>.from(controller.shopData),
        ));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLimitExceeded ? Icons.warning_amber_rounded : Icons.receipt_long,
              color: mainColor,
              size: 18,
            ),
            const SizedBox(width: 6),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "الفاتورة",
                  style: TextStyle(
                    fontSize: 9,
                    color: isLimitExceeded ? Colors.red.shade700 : Colors.grey.shade700,
                    fontWeight: FontWeight.bold,
                    height: 1.1,
                  ),
                ),
                Text(
                  "$formattedDues د.ع",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isLimitExceeded ? Colors.red.shade700 : Colors.black87,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 🌟 انتظار اكتمال دالة _prepareScreenData قبل رسم التبويبات والأيقونات
    if (!_isScreenReady) {
      return const Scaffold(
        backgroundColor: Color(0xFFF5F5F7),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF0083B0))),
      );
    }

    int totalUnread = _unreadCompanyNotifsCount;
    bool hasNewNotifications = totalUnread > 0;

    return Obx(() {
      if (controller.isLoading.value && controller.shopData.isEmpty) {
        return const Scaffold(
          backgroundColor: Color(0xFFF5F5F7),
          body: Center(child: CircularProgressIndicator(color: Color(0xFF0083B0))),
        );
      }

      const tabCount = 4;
      int safeInitialTab = widget.initialTab >= tabCount ? 0 : widget.initialTab;

      int dues = (controller.shopData['commissionDues'] as num?)?.toInt() ?? 0;
      int limit = (controller.shopData['creditLimit'] as num?)?.toInt() ?? 50000;
      bool isLimitExceeded = dues >= limit;

      return DefaultTabController(
        key: ValueKey('tabs_${controller.shopPhone}_$tabCount'),
        length: tabCount,
        initialIndex: safeInitialTab,
        child: Scaffold(
          backgroundColor: const Color(0xFFF5F5F7),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0083B0),
            titleSpacing: 0,
            centerTitle: true,
            elevation: 0,
            
            // 1. منطقة اليمين (البروفايل - مفعل وسريع الاستجابة)
            leadingWidth: 65,
            leading: Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: _buildClickableAvatar(),
              ),
            ),
            
            // 2. منطقة الوسط (تم إزالة التوصيل)
            title: const SizedBox.shrink(),

            // 3. منطقة اليسار (الإشعارات والفاتورة)
            actions: [
              // --- زر الجرس (مفعل دائماً ويفتح نافذة الإشعارات فوراً عند الضغط) ---
              Center(
                child: AnimatedBuilder(
                  animation: _blinkColor,
                  builder: (context, child) {
                    return Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.notifications_active,
                            color: hasNewNotifications ? _blinkColor.value : Colors.white,
                            size: 28,
                          ),
                          onPressed: () {
                            // 🌟 يفتح نافذة الإشعارات دائماً بدون تجميد حتى لو كانت فارغة
                         showTraderNotificationsBottomSheet(
                              context: context,
                              unreadCompanyNotifsCount: _unreadCompanyNotifsCount,
latestCompanyNotifs: _latestCompanyNotifs,                              onSeen: () async {
                                _lastSeenTime = DateTime.now();
                                SharedPreferences prefs = await SharedPreferences.getInstance();
                                await prefs.setString('last_seen_notifications_time', _lastSeenTime.toIso8601String());
                                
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
                          },
                        ),
                        if (totalUnread > 0)
                          Positioned(
                            top: 6,
                            right: 6,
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
                  },
                ),
              ),
              
              const SizedBox(width: 12), // مسافة أمان للجرس من جهة اليسار
            ],
            bottom: TabBar(
              isScrollable: false,
              labelPadding: EdgeInsets.zero,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              indicatorColor: Colors.orange,
              indicatorWeight: 4,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
              tabs: [
                const Tab(
                  text: "أجهزة",
                  icon: Icon(Icons.devices_other),
                ),
                const Tab(
                  text: "اكسسوارات",
                  icon: Icon(Icons.headphones),
                ),
                Tab(
                  text: "طلبات التجهيز",
                  icon: Obx(() {
                    return SmartBadge(
                      count: traderCtrl.preparationOrdersCount,
                      tabIndex: 2,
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
            child: TabBarView(
              children: [
                isLimitExceeded
                    ? _buildLimitExceededMessage()
                    : const ToolsTabWidget(category: 'الأجهزة '),
                isLimitExceeded
                    ? _buildLimitExceededMessage()
                    : const ToolsTabWidget(category: 'اكسسوارات'),
                _buildProtectedOrders(),
                _buildProtectedOrders(isPreparedTab: true),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildProtectedOrders({bool isPreparedTab = false}) {
    return Obx(() {
      if (traderCtrl.isCheckingSession.value) {
        return const Center(child: CircularProgressIndicator());
      }
      if (traderCtrl.ordersFailed.value) {
        return Center(
          child: OutlinedButton.icon(
            onPressed: traderCtrl.listenToIncomingOrders,
            icon: const Icon(Icons.refresh),
            label: const Text('تعذّر تحميل الطلبات. حاول مرة ثانية'),
          ),
        );
      }
      if (!traderCtrl.isVerified.value) {
        return Center(
          child: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => LoginScreen(prefilledPhone: controller.shopPhone),
            )),
            icon: const Icon(Icons.login),
            label: const Text('الدخول إلى حساب المحل'),
          ),
        );
      }
      return TraderOrdersTabWidget(isPreparedTab: isPreparedTab);
    });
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
  @override
  State<SmartBadge> createState() => _SmartBadgeState();
}

class _SmartBadgeState extends State<SmartBadge> {
  int _seenCount = 0;
  TabController? _tabController;
  bool _isSharedPrefsLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabController = DefaultTabController.of(context);
    _tabController?.removeListener(_handleTabChange);
    _tabController?.addListener(_handleTabChange);
    _checkActive();
  }

  @override
  void didUpdateWidget(SmartBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isLoading) _checkActive();
  }

  void _handleTabChange() {
    _checkActive();
  }

  void _checkActive() {
    if (_tabController != null && _tabController!.index == widget.tabIndex && !widget.isLoading && _isSharedPrefsLoaded) {
      if (_seenCount != widget.count) {
        _seenCount = widget.count;
        _saveData(widget.count);
        if (mounted) setState(() {});
      }
    }
  }

  @override
  void dispose() {
    _tabController?.removeListener(_handleTabChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading || !_isSharedPrefsLoaded) return Badge(isLabelVisible: false, child: Icon(widget.icon));

    int unread = widget.count - _seenCount;
    if (unread < 0) {
      _seenCount = widget.count;
      _saveData(widget.count);
      unread = 0;
    }

    return Badge(
      isLabelVisible: unread > 0,
      label: Text(
        unread > 9 ? '9+' : unread.toString(),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
      ),
      backgroundColor: Colors.red,
      child: Icon(widget.icon),
    );
  }
}