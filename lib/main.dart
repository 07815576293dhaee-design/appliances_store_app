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
// استدعاء ملف الإشعارات في الأعلى
import 'widgets/notification_service.dart';
// استدعاء ملف الإشعارات في الأعلى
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
  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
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

 Future<void> _checkLoginStatus() async {
    await Future.delayed(const Duration(seconds: 1));
    final prefs = await SharedPreferences.getInstance();
    final String? shopPhone = prefs.getString('shop_phone');

    if (shopPhone == null || shopPhone.isEmpty) {
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MaintenanceFormScreen()));
      return;
    }

    try {
      // 🌟 1. ضمان تفعيل مصادقة الفايربيس قبل أي قراءة لكي لا يرفض السيرفر جلب الأقسام والطلبات
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }

      // 🌟 2. توحيد صيغة الرقم لضمان التطابق 100%
      String cleanPhone = shopPhone.replaceAll(RegExp(r'[^\d]'), '');
      if (cleanPhone.startsWith('964')) cleanPhone = '0${cleanPhone.substring(3)}';
      if (cleanPhone.startsWith('00964')) cleanPhone = '0${cleanPhone.substring(5)}';
      await prefs.setString('shop_phone', cleanPhone);

      final snapshot = await FirebaseFirestore.instance
          .collection('shops')
          .where('phone', isEqualTo: cleanPhone)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final data = snapshot.docs.first.data();
        bool isApproved = data.containsKey('isApproved') ? data['isApproved'] : false;

        // 🌟 3. حفظ بيانات المحل في الكاش فوراً (مع استبعاد Timestamp لكي لا يفشل الحفظ)
        Map<String, dynamic> cacheableMap = Map<String, dynamic>.from(data);
        cacheableMap.removeWhere((key, value) => value is Timestamp);
        await prefs.setString('cached_shop_data', jsonEncode(cacheableMap));

        if (mounted) {
          if (isApproved) {
            // 🌟 4. تهيئة الكنترولرات بالبيانات الجاهزة قبل فتح OrdersScreen!
            Get.delete<OrdersController>(force: true);
            Get.delete<TraderOrdersController>(force: true);
            
            final ordersCtrl = Get.put(OrdersController(), permanent: true);
            ordersCtrl.shopPhone = cleanPhone;
            ordersCtrl.shopData.assignAll(data);
            ordersCtrl.isLoading.value = false;

            final traderCtrl = Get.put(TraderOrdersController(), permanent: true);
            traderCtrl.listenToIncomingOrders(forcePhone: cleanPhone);

            Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const OrdersScreen()));
          } else {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => WaitingScreen(userPhone: cleanPhone)));
          }
        }
      } else {
        if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MaintenanceFormScreen()));
      }
    } catch (e) {
      debugPrint("خطأ في SplashScreen: $e");
      // في حال ضعف الإنترنت، نفتح الشاشة بالاعتماد على الكاش المحفوظ بدلاً من رميه لشاشة التسجيل
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const OrdersScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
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
  const MaintenanceFormScreen({super.key});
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

  File? _deviceImageFile;
  File? _shopImageFile;
  bool _isLoading = false;
  bool _showSuccessOverlay = false; 
  double? _latitude;
  double? _longitude;
String _selectedMerchantType = 'هواتف'; // تحديد القيمة الافتراضية للنوع // تحديد القيمة الافتراضية للنوع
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
    if (mounted) Navigator.pop(context); 

    if (repSnap.docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("عذراً، رقم المندوب المكتوب غير مسجل في النظام!"), backgroundColor: Colors.red));
      return false; 
    }

    return true; 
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
      var existingShop = await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: cleanPhone).limit(1).get();
      
      if (existingShop.docs.isNotEmpty) {
        setState(() => _isLoading = false); // نوقف التحميل إذا وجدنا الرقم
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("هذا الرقم مسجل مسبقاً! جاري تحويلك لتسجيل الدخول..."), backgroundColor: Colors.orange));
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => LoginScreen(prefilledPhone: cleanPhone)));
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

      // حفظ البيانات في الفايربيس
      await FirebaseFirestore.instance.collection('shops').add({
        "technicianName": _nameController.text.trim(),
        "phone": cleanPhone, 
        "shopName": _faultController.text.trim(),
        "area": _areaController.text.trim(), 
        "representativePhone": _normalizePhone(_repPhoneController.text), 
        "ownerImageUrl": deviceImageUrl, 
        "shopImageUrl": shopImageUrl,   
        "latitude": _latitude,   
        "longitude": _longitude, 
        "isApproved": false, 
        "status": "pending",
        "merchantType": _selectedMerchantType,
        "createdAt": FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));
      
      // إرسال الإشعار للإدارة
      await FirebaseFirestore.instance.collection('admin_notifications').add({
        'title': '🏪 طلب انضمام فني صيانة جديد!',
        'body': 'المحل ${_faultController.text.trim()} (بإدارة: ${_nameController.text.trim()}) بانتظار موافقتك الآن.',
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));

      if (!mounted) return;
      setState(() => _isLoading = false);
      setState(() => _showSuccessOverlay = true);

      await Future.delayed(const Duration(seconds: 3));
      if (mounted) {
        setState(() => _showSuccessOverlay = false);
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => LoginScreen(prefilledPhone: cleanPhone)));
      }
      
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
                     Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: DropdownButtonFormField<String>(
                            value: _selectedMerchantType,
                            decoration: InputDecoration(
                              labelText: "نوع التجارة",
                              prefixIcon: const Icon(Icons.category, color: Color(0xFF0083B0)),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Colors.black12, width: 1)),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF0083B0), width: 1.5)),
                            ),
                           items: [
                              'هواتف', 
                              'كهربائيات'
                            ].map((String type) {
                              return DropdownMenuItem<String>(
                                value: type,
                                child: Text(type, style: const TextStyle(fontWeight: FontWeight.bold)),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedMerchantType = value!;
                              });
                            },
                          ),
                        ),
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
                            onPressed: _submitData, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                            icon: const Icon(Icons.send, color: Colors.white), label: const Text("حفظ ومتابعة التوثيق", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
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
            if (_showSuccessOverlay) Positioned.fill(
              child: Container(
                color: Colors.white.withOpacity(0.95), 
                child: Center(
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Container(
                      margin: const EdgeInsets.all(24), padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 24),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.black12, width: 1.5), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 15, offset: Offset(0, 5))]),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle, color: Colors.green, size: 65),
                          SizedBox(height: 20),
                          Text("تم استلام المعلومات بنجاح", textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.green)),
                          SizedBox(height: 8),
                          Text("سيتم توجيهك لشاشة توثيق هاتف المحل...", textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black87, fontWeight: FontWeight.w500)),
                        ],
                      ),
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
  final TextEditingController _otpController = TextEditingController();
  bool _isLoading = false;
  bool _otpSent = false;
  String _verificationId = "";
  String _cleanPhoneForLogin = "";

  @override void initState() {
    super.initState();
    if (widget.prefilledPhone != null) _loginPhoneController.text = widget.prefilledPhone!;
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

  Future<void> _verifyPhoneNumber() async {
    if (_loginPhoneController.text.trim().isEmpty) return;
    String checkPhone = _normalizePhone(_loginPhoneController.text);
    if (!checkPhone.startsWith('078') && !checkPhone.startsWith('077')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("عذراً، يجب أن يبدأ الرقم بـ 078 أو 077"), backgroundColor: Colors.red));
      return;
    }
    if (checkPhone.length != 11) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("الرقم المدخل غير صحيح، يجب أن يتكون من 11 رقماً!"), backgroundColor: Colors.red));
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      _cleanPhoneForLogin = checkPhone;
      
      var snap = await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: _cleanPhoneForLogin).limit(1).get();

    if (snap.docs.isNotEmpty) {
        // 🌟 الدخول المباشر السريع بدون SMS (مع تسجيل مجهول لفتح قواعد فايربيس) 🌟
        try {
          await FirebaseAuth.instance.signInAnonymously();
          await _loginUser(); 
        } catch (authError) {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("يرجى تفعيل (Anonymous) في إعدادات فايربيس أولاً"), backgroundColor: Colors.red));
          }
        }
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("هذا الرقم غير مسجل، يرجى التسجيل أولاً"), backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("حدث خطأ: $e"), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _verifyOTPAndLogin() async {
    if (_otpController.text.trim().length != 6) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      PhoneAuthCredential credential = PhoneAuthProvider.credential(verificationId: _verificationId, smsCode: _otpController.text.trim());
      await FirebaseAuth.instance.signInWithCredential(credential);
       
      await _loginUser();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("الرمز غير صحيح، حاول مرة أخرى"), backgroundColor: Colors.red));
      }
    }
  }
Future<void> _loginUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_shop_data'); // 🌟 مسح أي كاش سابق قبل الدخول بالحساب الجديد
    await prefs.setString('shop_phone', _cleanPhoneForLogin);
    
    // 🌟 تنظيف الذاكرة بالكامل لضمان تحميل طلبات وتبويبات الحساب الجديد فقط
    Get.delete<OrdersController>(force: true);
    Get.delete<TraderOrdersController>(force: true);

    // 🌟 حفظ التوكن فوراً بعد نجاح تسجيل الدخول
    await NotificationService.saveDeviceToken();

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
              
              if (!_otpSent) ...[
                TextField(controller: _loginPhoneController, decoration: const InputDecoration(labelText: "رقم هاتف الشركة", border: OutlineInputBorder(), prefixIcon: Icon(Icons.phone)), keyboardType: TextInputType.phone),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity, height: 50, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0)), onPressed: _isLoading ? null : _verifyPhoneNumber, child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("إرسال رمز التأكيد", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)))),
              ] else ...[
                TextField(controller: _otpController, decoration: const InputDecoration(labelText: "أدخل الرمز (6 أرقام)", border: OutlineInputBorder(), prefixIcon: Icon(Icons.sms)), keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, letterSpacing: 5)),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity, height: 50, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.green), onPressed: _isLoading ? null : _verifyOTPAndLogin, child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("تأكيد وتسجيل الدخول", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)))),
              ]
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class WaitingScreen extends StatelessWidget {
  final String userPhone;
  const WaitingScreen({super.key, required this.userPhone});

  @override Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: userPhone).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        var docs = snapshot.data!.docs;
        if (docs.isNotEmpty) {
          final data = docs.first.data() as Map<String, dynamic>?;
          bool isApproved = (data != null && data.containsKey('isApproved')) ? data['isApproved'] : false; 
          if (isApproved == true) {
            WidgetsBinding.instance.addPostFrameCallback((_) { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const OrdersScreen())); });
          }
        }
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.access_time_filled, size: 90, color: Colors.orange),
                  SizedBox(height: 20),
                  Text("حسابك قيد المراجعة ⏳", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.orange)),
                  SizedBox(height: 10),
                  Text("تم توثيق هاتفك بنجاح. بمجرد موافقة الإدارة، سيتم فتح التطبيق آلياً.", textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
                  SizedBox(height: 30),
                  CircularProgressIndicator(color: Color(0xFF0083B0)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}