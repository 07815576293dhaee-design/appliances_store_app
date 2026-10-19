import 'package:get/get.dart';
import 'dart:async';
import 'dart:convert'; 
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DeliveryController extends GetxController {
  var isDeliveryAvailable = false.obs;
  var regionPrices = <String, double>{}.obs; 
  
  // 🌟 جديد: قائمة للمحافظات الإضافية المدعومة بالتوصيل
  var extraGovernorates = <String>[].obs; 
  
  var showDistanceCounter = false.obs;
  Timer? _distanceTimer;

  var activeEditRegion = ''.obs;
  Timer? _editTimer;

  void setEditingRegion(String regionName) {
    activeEditRegion.value = regionName;
    _startEditTimer();
  }

  void _startEditTimer() {
    _editTimer?.cancel();
    _editTimer = Timer(const Duration(seconds: 10), () {
      activeEditRegion.value = ''; 
    });
  }

  @override
  void onInit() {
    super.onInit();
    _loadSavedData();
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    isDeliveryAvailable.value = prefs.getBool('isDeliveryAvailable') ?? false;
    
    String? pricesJson = prefs.getString('regionPrices');
    if (pricesJson != null) {
      Map<String, dynamic> decoded = json.decode(pricesJson);
      regionPrices.assignAll(decoded.map((key, value) => MapEntry(key, (value as num).toDouble())));
    }

    // 🌟 جديد: تحميل المحافظات الإضافية
    List<String>? savedGovs = prefs.getStringList('extraGovernorates');
    if (savedGovs != null) {
      extraGovernorates.assignAll(savedGovs);
    }
  }

  Future<void> _updateFirestore(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    String? shopPhone = prefs.getString('shop_phone');
    if (shopPhone == null) return;

    try {
      var snap = await FirebaseFirestore.instance.collection('shops').where('phone', isEqualTo: shopPhone).limit(1).get();
      if (snap.docs.isNotEmpty) {
        await snap.docs.first.reference.update(data);
      }
    } catch (e) {
      print("خطأ في تحديث الفايربيس: $e");
    }
  }

  // 🌟 تم تعديل الدالة لحفظ المحافظات الإضافية أيضاً
  Future<void> _saveAndPushPrices() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('regionPrices', json.encode(regionPrices)); 
    await prefs.setStringList('extraGovernorates', extraGovernorates.toList()); // حفظ المحافظات محلياً
    
    await _updateFirestore({
      'regionPrices': regionPrices,
      'extraGovernorates': extraGovernorates.toList(), // رفع المحافظات للسيرفر
    }); 
  }

  // 🌟 جديد: دوال إضافة وحذف المحافظات
  void addGovernorate(String gov) {
    if (!extraGovernorates.contains(gov)) {
      extraGovernorates.add(gov);
      _saveAndPushPrices();
    }
  }

 void removeGovernorate(String gov, List<String> regionsToRemove) {
    extraGovernorates.remove(gov);
    // مسح أسعار المناطق التابعة لهذه المحافظة فقط
    regionPrices.removeWhere((key, value) => regionsToRemove.contains(key));
    _saveAndPushPrices();
  }

 void toggleDelivery(bool value) async {
    isDeliveryAvailable.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDeliveryAvailable', value);
    await _updateFirestore({'isDeliveryAvailable': value});

    // تم إلغاء ظهور الشريط عند تفعيل السويتش
    if (!value) {
      showDistanceCounter.value = false;
      _distanceTimer?.cancel();
    }
  }

  void toggleRegion(String region) {
    if (regionPrices.containsKey(region)) {
      regionPrices.remove(region);
    } else {
      regionPrices[region] = 0.0; 
    }
    _saveAndPushPrices();
  }

  void adjustPrice(String region, double amount) {
    if (regionPrices.containsKey(region)) {
      double newPrice = regionPrices[region]! + amount;
      if (newPrice < 0) newPrice = 0;
      regionPrices[region] = newPrice;
      _saveAndPushPrices(); 
    }
  }

  void showBannerTemp() {
    _distanceTimer?.cancel();
    showDistanceCounter.value = true;
    _distanceTimer = Timer(const Duration(seconds: 4), () {
      showDistanceCounter.value = false;
    });
  }

  void cancelTimerTemp() {
    _distanceTimer?.cancel();
  }

  @override
  void onClose() {
    _distanceTimer?.cancel();
    _editTimer?.cancel(); 
    super.onClose();
  }
}