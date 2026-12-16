import 'widgets/shop_phone_verification.dart' show internationalShopPhone;
import 'widgets/retail_shop_session.dart';
// في أعلى الملف (أضف الاستيرادين مع orders_controller):
import 'controller/orders_controller.dart';
import 'controller/trader_orders_controller.dart';
import 'dart:convert';
import 'package:get/get.dart';
import 'views/banned_screen.dart'; // مسار ملف الحظر الذي أنشأناه
import 'dart:io';
import 'dart:async'; 
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart'; 
import 'package:firebase_auth/firebase_auth.dart'; 
import 'package:google_maps_flutter/google_maps_flutter.dart'; 
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';

// استدعاء ملفات التطبيق من المجلدات الجديدة
import 'firebase_options copy.dart'; 
import 'views/orders_screen.dart'; 
import 'views/location_picker.dart'; 
import 'widgets/notification_service.dart';

List<CameraDescription> cameras = [];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    
    // 🌟 تهيئة الإشعارات بسطر واحد فقط
    await NotificationService.initialize();
    
  } catch (e) {
    debugPrint("تنبيه: تأكد من ربط مشروعك بملف Firebase بشكل صحيح: $e");
  }
  
  try {
    cameras = await availableCameras();
  } catch (e) {
    debugPrint("الكاميرات غير متاحة: $e");
  }

  runApp(const PhoneMaintenanceApp());
}

class PhoneMaintenanceApp extends StatelessWidget {
  const PhoneMaintenanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp( // 👈 هذا هو الجزء الجديد (GetMaterialApp)
      title: 'وكلاء صيانة الهواتف',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'IQ'),
      supportedLocales: const [Locale('ar', 'IQ')],
      // ... باقي الأكواد تبقى كما هي تماماً بدون تغيير
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.light, 
        scaffoldBackgroundColor: const Color(0xFFF5F5F7), 
        colorScheme: const ColorScheme.light(primary: Color(0xFF0083B0), secondary: Color(0xFF00B4DB)),
        useMaterial3: true,
      ),
      home: const SplashScreen(), 
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _loadFailed = false;
  late final StreamSubscription<RemoteMessage> _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
    _notificationSubscription = FirebaseMessaging.onMessageOpenedApp.listen((message) async {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || (prefs.getString('shop_phone') ?? '').isEmpty ||
          FirebaseAuth.instance.currentUser == null) {
        return;
      }
      String? type = message.data['type'];
      
      if (type == 'new_company_order') {
        // يوجه التاجر مباشرة إلى تبويب "طلبات التجهيز" (التبويب الثالث)
        Get.offAll(() => const OrdersScreen(initialTab: 2)); 
    } else if (type == 'stock_empty') {
        int targetTab = 0; 
        
        // 🌟 خط دفاع للإشعارات القديمة: الفحص من خلال النص
        String title = message.notification?.title ?? '';
        String body = message.notification?.body ?? '';
        if (title.contains('أداة') || body.contains('أداة') || title.contains('أدوات') || body.contains('أدوات')) {
          targetTab = 1; 
        }

        if (message.data['tabIndex'] != null) {
          targetTab = int.tryParse(message.data['tabIndex'].toString()) ?? targetTab;
        }

        if (message.data['targetId'] != null) {
          final ordersCtrl = Get.put(OrdersController());
          if (targetTab == 1) {
            ordersCtrl.targetAutoOpenToolId = message.data['targetId'];
          } else {
            ordersCtrl.targetAutoOpenPartId = message.data['targetId'];
          }
        }
        
        Get.offAll(() => OrdersScreen(initialTab: targetTab)); 
      } else {
        Get.offAll(() => const OrdersScreen(initialTab: 0)); 
      }
    });
  }

  @override
  void dispose() {
    _notificationSubscription.cancel();
    super.dispose();
  }

  Future<void> _checkLoginStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPhone = prefs.getString('shop_phone');
      final user = await shopDeviceUser();
      final application = (await shopApplication(user)
          .get(const GetOptions(source: Source.server))).data();
      if (!mounted) return;

      void open(Widget page) => Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => page),
      );

      if (application?['status'] == 'pending') {
        open(WaitingScreen(user: user, initialApplication: application));
        return;
      }
      if (application?['status'] == 'withdrawn') {
        open(MaintenanceFormScreen(prefilledApplication: application));
        return;
      }
      final international = internationalShopPhone(savedPhone ?? '');
      final phone = international == null ? null : '0${international.substring(4)}';
      final session = phone == null ? null : RetailShopSession.from(user, phone, application);
      if (session == null ||
          (session.shopId != null && prefs.getString(RetailShopSession.loginUidKey) != user.uid)) {
        final candidate = application?['phone'];
        final approvedPhone = application?['status'] == 'approved' && candidate is String
            ? candidate
            : null;
        if (approvedPhone != null || phone != null) {
          open(LoginScreen(prefilledPhone: approvedPhone ?? phone));
        } else {
          open(const MaintenanceFormScreen());
        }
        return;
      }

      final shops = FirebaseFirestore.instance.collection('shops');
      final data = session.shopId != null
          ? (await shops.doc(session.shopId).get()).data()
          : (await shops.where('phone', isEqualTo: phone).limit(1).get())
              .docs.firstOrNull?.data();
      if (!mounted) return;
      if (data?['isBanned'] == true) {
        open(BannedScreen(
          reason: data?['banReason']?.toString() ?? 'مخالفة',
          banUntil: (data?['banUntil'] as Timestamp?)?.toDate(),
        ));
        return;
      }
      if (data == null || data['isApproved'] != true) {
        open(LoginScreen(prefilledPhone: phone));
        return;
      }

      final cache = Map<String, dynamic>.from(data)
        ..removeWhere((_, value) => value is Timestamp);
      await prefs.setString('cached_shop_data', jsonEncode(cache));
      if (!mounted) return;
      Get.delete<OrdersController>(force: true);
      Get.delete<TraderOrdersController>(force: true);
      final orders = Get.put(OrdersController(), permanent: true);
      orders.shopPhone = session.phone;
      orders.shopData.assignAll(data);
      orders.isLoading.value = false;
      open(const OrdersScreen());
    } catch (error) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadFailed) {
      return Scaffold(
        body: Center(
          child: OutlinedButton(
            onPressed: () {
              setState(() => _loadFailed = false);
              _checkLoginStatus();
            },
            child: const Text('تعذّر تحميل جلسة المحل. حاول مرة ثانية'),
          ),
        ),
      );
    }
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.storefront, size: 80, color: Color(0xFF0083B0)),
            SizedBox(height: 15),
            CircularProgressIndicator(),
            SizedBox(height: 10),
            Text('جاري التحقق من بيانات المحل...', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}

// ===============================================
// شاشة تسجيل المحلات 
// ===============================================
class MaintenanceFormScreen extends StatefulWidget {
  const MaintenanceFormScreen({
    super.key,
    this.prefilledPhone,
    this.prefilledApplication,
    this.waitingUser,
  });

  final String? prefilledPhone;
  final Map<String, dynamic>? prefilledApplication;
  final User? waitingUser;
  @override
  State<MaintenanceFormScreen> createState() => _MaintenanceFormScreenState();
}

class _MaintenanceFormScreenState extends State<MaintenanceFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _areaController = TextEditingController(); 
  final TextEditingController _faultController = TextEditingController(); 
  final TextEditingController _repPhoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _waitingUser = widget.waitingUser;
    final application = widget.prefilledApplication;
    _phoneController.text = widget.prefilledPhone ?? application?['phone']?.toString() ?? '';
    _nameController.text = application?['technicianName']?.toString() ?? '';
    _faultController.text = application?['shopName']?.toString() ?? '';
    _areaController.text = application?['area']?.toString() ?? '';
    _repPhoneController.text = application?['representativePhone']?.toString() ?? '';
    _latitude = (application?['latitude'] as num?)?.toDouble();
    _longitude = (application?['longitude'] as num?)?.toDouble();
  }

  File? _deviceImageFile;
  File? _shopImageFile;
  bool _isLoading = false;
  double? _latitude;
  double? _longitude;
  User? _waitingUser;

 void _showLocationOptions() async {
    final LatLng? pickedLocation = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const MapPickerScreen()),
    );

    if (pickedLocation != null && mounted) {
      setState(() {
        _latitude = pickedLocation.latitude;
        _longitude = pickedLocation.longitude;
        _areaController.text = "تم التحديد عبر الخريطة";
      });
    }
  }
  Future<void> _takePhoto({required bool isShopPhoto}) async {
    if (cameras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("الكاميرا الحية غير متوفرة حالياً")));
      return;
    }
    final dynamic capturedPath = await Navigator.push(context, MaterialPageRoute(builder: (context) => const RegularCameraScreen()));
    if (!mounted) return;
    if (capturedPath != null && capturedPath is String) {
      setState(() {
        if (isShopPhoto) _shopImageFile = File(capturedPath);
        else _deviceImageFile = File(capturedPath);
      });
    }
  }

  void _showFullImage(File imageFile) {
    showDialog(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(child: InteractiveViewer(child: Image.file(imageFile, fit: BoxFit.contain))),
            Positioned(top: 40, right: 20, child: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 30), onPressed: () => Navigator.pop(context))),
          ],
        ),
      ),
    );
  }

  String _normalizePhone(String rawNumber) {
    String phone = rawNumber;
    const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    for (int i = 0; i < arabic.length; i++) {
      phone = phone.replaceAll(arabic[i], english[i]);
    }
    return phone.replaceAll(RegExp(r'[^0-9]'), '');
  }

  String? _validateAllFields() {
    if (_nameController.text.trim().isEmpty) return "الرجاء إدخال الاسم";
    String cleanShopPhone = _normalizePhone(_phoneController.text);
    if (cleanShopPhone.isEmpty) return "الرجاء إدخال رقم الهاتف";
    if (!cleanShopPhone.startsWith('078') && !cleanShopPhone.startsWith('077')) return "رقم المحل يجب أن يبدأ بـ 078 أو 077";
    if (cleanShopPhone.length != 11) return "رقم الشركة يجب أن يتكون من 11 رقماً";
    if (_faultController.text.trim().isEmpty) return "الرجاء إدخال اسم  الشركة";
    if (_latitude == null || _longitude == null) return "الرجاء تحديد الموقع الجغرافي";
    if (_deviceImageFile == null) return "الرجاء التقاط صورة لمالك الشركة";
    if (_shopImageFile == null) return "الرجاء التقاط صورة لواجهة الشركة";
    return null;
  }

  Future<bool> _verifyRepresentativeIfNeeded() async {
    String repPhone = _normalizePhone(_repPhoneController.text);
    if (repPhone.isEmpty) return true; 

    if (!repPhone.startsWith('078') && !repPhone.startsWith('077')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("رقم المندوب يجب أن يبدأ بـ 078 أو 077"), backgroundColor: Colors.red));
      return false;
    }
    if (repPhone.length != 11) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("رقم المندوب يجب أن يتكون من 11 رقماً"), backgroundColor: Colors.red));
      return false;
    }

    showDialog(context: context, barrierDismissible: false, builder: (context) => const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0))));
    var repSnap = await FirebaseFirestore.instance.collection('representatives').where('phone', isEqualTo: repPhone).limit(1).get();
    if (!mounted) return false;
    Navigator.pop(context);

    if (repSnap.docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("عذراً، رقم المندوب المكتوب غير مسجل في النظام!"), backgroundColor: Colors.red));
      return false; 
    }

    return true; 
  }
  Future<void> _showWaitingScreen(User user) async {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _waitingUser = user;
    });
    final withdrawn = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => WaitingScreen(user: user, hasFormBehind: true),
      ),
    );
    if (mounted && withdrawn == true) {
      setState(() => _waitingUser = null);
    }
  }

  Future<void> _submitData() async {
    // 🌟 1. منع تعدد النقرات (حماية الزر الفورية)
    if (_isLoading) return;

    final error = _validateAllFields();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error), backgroundColor: Colors.red));
      return;
    }

    // 🌟 2. التعديل السحري: تشغيل دائرة التحميل وقفل الزر *قبل* الاتصال بقاعدة البيانات لمنع التكرار نهائياً
    setState(() => _isLoading = true);

    String cleanPhone = _normalizePhone(_phoneController.text);
    
    try {
      final user = await shopDeviceUser();
      final application = shopApplication(user);
      final existing = (await application.get(const GetOptions(source: Source.server))).data();
      if (!mounted) return;
      if (existing?['status'] == 'pending') {
        await _showWaitingScreen(user);
        return;
      }
      if (existing?['status'] == 'approved') {
        Navigator.pushReplacement(context, MaterialPageRoute(
          builder: (_) => LoginScreen(prefilledPhone: existing?['phone'] as String?),
        ));
        return;
      }

      FocusScope.of(context).unfocus();

      bool isRepVerified = await _verifyRepresentativeIfNeeded();
      if (!isRepVerified) {
        setState(() => _isLoading = false); // نوقف التحميل إذا فشل التحقق من المندوب
        return; 
      }

      String deviceImageUrl = "";
      String shopImageUrl = "";
      final storage = FirebaseStorage.instance;
      String timeStamp = DateTime.now().millisecondsSinceEpoch.toString();

      // رفع الصورة الأولى 
      if (_deviceImageFile != null) {
        final deviceRef = storage.ref().child('shops_images/${cleanPhone}_${timeStamp}_owner.jpg');
        await deviceRef.putFile(_deviceImageFile!).timeout(const Duration(seconds: 15));
        deviceImageUrl = await deviceRef.getDownloadURL();
      }

      // رفع الصورة الثانية 
      if (_shopImageFile != null) {
        final shopRef = storage.ref().child('shops_images/${cleanPhone}_${timeStamp}_shop.jpg');
        await shopRef.putFile(_shopImageFile!).timeout(const Duration(seconds: 15));
        shopImageUrl = await shopRef.getDownloadURL();
      }

      final batch = FirebaseFirestore.instance.batch();
      batch.set(application, {
        'technicianName': _nameController.text.trim(),
        'phone': cleanPhone,
        'shopName': _faultController.text.trim(),
        'merchantType': 'بيع الهواتف والكهربائيات',
        'area': _areaController.text.trim(),
        'representativePhone': _normalizePhone(_repPhoneController.text),
        'ownerImageUrl': deviceImageUrl,
        'shopImageUrl': shopImageUrl,
        'latitude': _latitude,
        'longitude': _longitude,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(shopApplicationNotification(user), {
        'title': 'طلب انضمام محل جديد',
        'body': '${_faultController.text.trim()} بانتظار الموافقة.',
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit().timeout(const Duration(seconds: 15));

      await _showWaitingScreen(user);

    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("تعذر الإرسال! يرجى التأكد من قوة الإنترنت والمحاولة مرة أخرى."), 
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          )
        );
      }
    }
  }

  Widget _buildTextField({required TextEditingController controller, required String label, required IconData icon, TextInputType keyboardType = TextInputType.text, bool isPhone = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextField(
        controller: controller, keyboardType: keyboardType,
        textDirection: isPhone ? TextDirection.ltr : TextDirection.rtl,
        textAlign: isPhone ? TextAlign.left : TextAlign.right,
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(color: Colors.black, fontSize: 15), 
        decoration: InputDecoration(
          labelText: label, prefixIcon: Icon(icon, color: const Color(0xFF0083B0)), filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Colors.black12, width: 1)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF0083B0), width: 1.5)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isLocationPicked = (_latitude != null && _longitude != null);
    return Scaffold(
      appBar: AppBar(centerTitle: true, backgroundColor: const Color(0xFF0083B0), title: const Text("تسجيل شركة جديدة", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      body: Form(
        key: _formKey,
        child: Stack(
          children: [
            Positioned.fill(
              child: SafeArea( 
                child: _isLoading ? const Center(child: CircularProgressIndicator()) : Directionality(
                  textDirection: TextDirection.rtl,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const SizedBox(height: 10),
                        _buildTextField(controller: _nameController, label: "اسم مالك الشركة الكامل", icon: Icons.person),
                        _buildTextField(controller: _phoneController, label: "رقم هاتف مالك الشركة", icon: Icons.phone, keyboardType: TextInputType.phone, isPhone: true),
                        _buildTextField(controller: _faultController, label: "اسم الشركة", icon: Icons.store),
                    
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(color: Colors.indigo.shade50, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.indigo.shade200)),
                          child: _buildTextField(controller: _repPhoneController, label: "رقم هاتف المندوب", icon: Icons.phone_android, keyboardType: TextInputType.phone, isPhone: true),
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: _showLocationOptions,
                          borderRadius: BorderRadius.circular(15),
                          child: Container(
                            height: 55, padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: isLocationPicked ? const Color(0xFFE8F5E9) : Colors.white, borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: isLocationPicked ? Colors.green.shade400 : Colors.black12, width: isLocationPicked ? 1.5 : 1),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(isLocationPicked ? Icons.check_circle : Icons.pin_drop, color: isLocationPicked ? Colors.green : const Color(0xFF0083B0), size: 20),
                                const SizedBox(width: 6),
                                Expanded(child: Text(isLocationPicked ? "تم تحديد الموقع بنجاح ✅" : "حدد موقع الشركة على الخريطة", textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(color: isLocationPicked ? Colors.green.shade800 : Colors.black87, fontWeight: FontWeight.bold, fontSize: 13))),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => _takePhoto(isShopPhoto: false), borderRadius: BorderRadius.circular(15),
                                child: Container(
                                  height: 55, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.black12)),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(_deviceImageFile == null ? Icons.camera_alt : Icons.check_circle, color: Colors.teal, size: 22),
                                      const SizedBox(width: 6),
                                      Expanded(child: Text(_deviceImageFile == null ? "صورة لمالك الشركة" : "تم التقاط الصورة", textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 11))),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12), 
                            Expanded(
                              child: InkWell(
                                onTap: () => _takePhoto(isShopPhoto: true), borderRadius: BorderRadius.circular(15),
                                child: Container(
                                  height: 55, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.black12)),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(_shopImageFile == null ? Icons.store_mall_directory : Icons.check_circle, color: const Color(0xFF0083B0), size: 22),
                                      const SizedBox(width: 6),
                                      Expanded(child: Text(_shopImageFile == null ? "صورة لواجهة الشركة" : "تم التقاط المحل", textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 11))),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_deviceImageFile != null || _shopImageFile != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_deviceImageFile != null) Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  GestureDetector(onTap: () => _showFullImage(_deviceImageFile!), child: Container(width: 90, height: 90, margin: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.teal, width: 2), image: DecorationImage(image: FileImage(_deviceImageFile!), fit: BoxFit.cover)))),
                                  Positioned(top: -5, right: 3, child: InkWell(onTap: () => setState(() => _deviceImageFile = null), child: const CircleAvatar(radius: 12, backgroundColor: Colors.red, child: Icon(Icons.close, size: 14, color: Colors.white)))),
                                ],
                              ),
                              if (_shopImageFile != null) Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  GestureDetector(onTap: () => _showFullImage(_shopImageFile!), child: Container(width: 90, height: 90, margin: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF0083B0), width: 2), image: DecorationImage(image: FileImage(_shopImageFile!), fit: BoxFit.cover)))),
                                  Positioned(top: -5, right: 3, child: InkWell(onTap: () => setState(() => _shopImageFile = null), child: const CircleAvatar(radius: 12, backgroundColor: Colors.red, child: Icon(Icons.close, size: 14, color: Colors.white)))),
                                ],
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 25),
                        SizedBox(
                          width: double.infinity, height: 55,
                          child: ElevatedButton.icon(
                            onPressed: _waitingUser == null
                                ? _submitData
                                : () => _showWaitingScreen(_waitingUser!),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                            icon: Icon(_waitingUser == null ? Icons.send : Icons.schedule, color: Colors.white),
                            label: Text(
                              _waitingUser == null ? 'إرسال الطلب للأدمن' : 'متابعة حالة الطلب',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text("هل لديك حساب فني معتمد؟ "),
                              TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const LoginScreen())), child: const Text("سجل دخول من هنا", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0083B0), decoration: TextDecoration.underline))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          ],
        ),
      ),
    );
  }
}

// ===============================================
// شاشة الكاميرا 
// ===============================================
class RegularCameraScreen extends StatefulWidget {
  const RegularCameraScreen({super.key});
  @override State<RegularCameraScreen> createState() => _RegularCameraScreenState();
}

class _RegularCameraScreenState extends State<RegularCameraScreen> {
  CameraController? _cameraController;
  bool _isTakingPicture = false;

  @override void initState() { super.initState(); _initializeSimpleCamera(); }
  void _initializeSimpleCamera() async {
    if (cameras.isNotEmpty) {
      _cameraController = CameraController(cameras[0], ResolutionPreset.high, enableAudio: false);
      await _cameraController!.initialize();
      if (!mounted) return;
      setState(() {});
    }
  }

  Future<void> _onCapturePressed() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || _isTakingPicture) return;
    setState(() => _isTakingPicture = true);
    try {
      final XFile photo = await _cameraController!.takePicture();
      if (mounted) Navigator.pop(context, photo.path);
    } catch (e) {
      debugPrint("فشل التقاط الصورة: $e");
    } finally {
      if (mounted) setState(() => _isTakingPicture = false);
    }
  }

  @override void dispose() { _cameraController?.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final mediaSize = MediaQuery.of(context).size;
    final scale = 1 / (_cameraController!.value.aspectRatio * mediaSize.aspectRatio);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: ClipRect(child: Transform.scale(scale: scale > 1 ? scale : 1, child: Center(child: CameraPreview(_cameraController!))))),
          Positioned(top: 50, left: 20, right: 20, child: Container(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)), child: const Text("يرجى تصوير الصورة المطلوبة بوضوح ثم اضغط زر التصوير 📸", textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)))),
          Positioned(bottom: 40, left: 0, right: 0, child: Center(child: GestureDetector(onTap: _onCapturePressed, child: CircleAvatar(radius: 38, backgroundColor: Colors.white, child: _isTakingPicture ? const CircularProgressIndicator(color: Color(0xFF0083B0)) : const CircleAvatar(radius: 32, backgroundColor: Colors.white, child: Icon(Icons.camera_alt, size: 32, color: Color(0xFF0083B0))))))),
          Positioned(top: 48, right: 16, child: CircleAvatar(backgroundColor: Colors.black45, child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)))),
        ],
      ),
    );
  }
}

// ===============================================
// شاشة تسجيل الدخول وتوثيق صاحب المحل
// ===============================================
class LoginScreen extends StatefulWidget {
  final String? prefilledPhone; 
  const LoginScreen({super.key, this.prefilledPhone});
  @override State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _loginPhoneController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _loginPhoneController.dispose();
    super.dispose();
  }

  @override void initState() {
    super.initState();
    if (widget.prefilledPhone != null) _loginPhoneController.text = widget.prefilledPhone!;
  }

  Future<void> _openApprovedShop() async {
    final international = internationalShopPhone(_loginPhoneController.text);
    if (international == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل رقم هاتف عراقي صالح.')),
      );
      return;
    }
    final phone = '0${international.substring(4)}';
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    try {
      final user = await shopDeviceUser();
      final application = (await shopApplication(user)
          .get(const GetOptions(source: Source.server))).data();
      if (!mounted) return;
      final session = RetailShopSession.from(user, phone, application);
      if (session == null) {
        if (application?['status'] == 'pending' && application?['phone'] == phone) {
          Navigator.pushReplacement(context, MaterialPageRoute(
            builder: (_) => WaitingScreen(user: user, initialApplication: application),
          ));
        } else if (application?['status'] == 'approved') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('استخدم الرقم الموجود في استمارة هذا الجهاز.')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('أرسل استمارة المحل حتى يعتمد الأدمن هذا الجهاز.')),
          );
          Navigator.pushReplacement(context, MaterialPageRoute(
            builder: (_) => MaintenanceFormScreen(prefilledPhone: phone),
          ));
        }
        return;
      }
      await _loginUser(session);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تسجيل الدخول. حاول مرة ثانية.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loginUser(RetailShopSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_shop_data'); // 🌟 مسح أي كاش سابق قبل الدخول بالحساب الجديد
    await prefs.setString('shop_phone', session.phone);
    await prefs.setString(RetailShopSession.loginUidKey, session.user.uid);
    
    // 🌟 تنظيف الذاكرة بالكامل لضمان تحميل طلبات وتبويبات الحساب الجديد فقط
    Get.delete<OrdersController>(force: true);
    Get.delete<TraderOrdersController>(force: true);

    // 🌟 حفظ التوكن فوراً بعد نجاح تسجيل الدخول
    unawaited(NotificationService.saveDeviceToken());

    if (mounted) Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const SplashScreen()), (route) => false);
  }

  @override Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(" توثيق الشركات ", style: TextStyle(color: Colors.white)), backgroundColor: const Color(0xFF0083B0)),
      body: SafeArea( 
        child: Directionality(
          textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.security, size: 80, color: Color(0xFF0083B0)),
              const SizedBox(height: 20),
              
              TextField(controller: _loginPhoneController, decoration: const InputDecoration(labelText: "رقم هاتف الشركة", border: OutlineInputBorder(), prefixIcon: Icon(Icons.phone)), keyboardType: TextInputType.phone),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, height: 50, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0)), onPressed: _isLoading ? null : _openApprovedShop, child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("تأكيد رقم المحل", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)))),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class WaitingScreen extends StatefulWidget {
  const WaitingScreen({
    super.key,
    required this.user,
    this.hasFormBehind = false,
    this.initialApplication,
  });

  final User user;
  final bool hasFormBehind;
  final Map<String, dynamic>? initialApplication;

  @override
  State<WaitingScreen> createState() => _WaitingScreenState();
}

class _WaitingScreenState extends State<WaitingScreen> {
  late final _application = shopApplication(widget.user);
  late final _updates = _application.snapshots(includeMetadataChanges: true);
  bool _withdrawing = false;

  void _returnToForm(Map<String, dynamic>? application) {
    final navigator = Navigator.of(context);
    if (widget.hasFormBehind && navigator.canPop()) {
      navigator.pop(true);
      return;
    }
    navigator.pushReplacement(MaterialPageRoute(
      builder: (_) => MaintenanceFormScreen(prefilledApplication: application),
    ));
  }

  Future<void> _withdrawAndReturn(Map<String, dynamic>? displayed) async {
    if (_withdrawing) return;
    setState(() => _withdrawing = true);
    try {
      final application = await FirebaseFirestore.instance
          .runTransaction<Map<String, dynamic>?>((transaction) async {
        final current = (await transaction.get(_application)).data();
        if (current?['status'] == 'approved') return null;
        if (current?['status'] == 'pending') {
          if (displayed != null && current?['createdAt'] != displayed['createdAt']) {
            throw StateError('تغيّر الطلب. راجع حالته وأعد المحاولة.');
          }
          transaction.update(_application, {'status': 'withdrawn'});
          transaction.delete(shopApplicationNotification(widget.user));
        }
        return current ?? displayed ?? <String, dynamic>{};
      });
      if (!mounted) return;
      if (application == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('وافق الأدمن على الطلب قبل سحبه.')),
        );
        return;
      }
      _returnToForm(application);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is StateError
              ? error.message
              : 'تعذّر سحب الطلب. تأكد من الاتصال وحاول مرة ثانية.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _updates,
      builder: (context, snapshot) {
        final application = snapshot.data?.data() ?? widget.initialApplication;
        final appBar = AppBar(
          title: const Text('طلب الانضمام'),
          leading: _withdrawing
              ? const Center(child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ))
              : BackButton(onPressed: () => _withdrawAndReturn(application)),
        );
        if (snapshot.hasError) {
          return Scaffold(
            appBar: appBar,
            body: const Center(child: Text('تعذّر تحميل حالة الطلب.')),
          );
        }
        final status = application?['status'];
        if (status == 'approved' && snapshot.data?.metadata.isFromCache == false) {
          return LoginScreen(prefilledPhone: application?['phone'] as String?);
        }
        if (status == 'rejected' || status == 'withdrawn') {
          return Scaffold(
            appBar: appBar,
            body: Center(child: FilledButton(
              onPressed: _withdrawing ? null : () => _returnToForm(application),
              child: Text(status == 'rejected'
                  ? 'لم يُعتمد الطلب. عدّل الاستمارة وأرسلها مجدداً'
                  : 'سُحب الطلب. افتح الاستمارة للإرسال مجدداً'),
            )),
          );
        }
        return Scaffold(
          appBar: appBar,
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.access_time_filled, size: 72, color: Colors.orange),
                  SizedBox(height: 16),
                  Text('حسابك قيد المراجعة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text('بعد موافقة الأدمن يظهر زر تأكيد رقم المحل للدخول.', textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
