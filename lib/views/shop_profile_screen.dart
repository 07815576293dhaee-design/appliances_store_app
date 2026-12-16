import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:appliances_store_app/widgets/animated_invoice_widget.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart'; // 👈 لإدارة التخزين (تسجيل الخروج)
import '../main.dart';
import '../widgets/retail_shop_session.dart';
import 'package:get/get.dart';
// في أعلى الملف (أضف الاستيرادين الجديدين تحت orders_controller):
import '../controller/orders_controller.dart';
import '../controller/trader_orders_controller.dart';
class ShopProfileScreen extends StatelessWidget {
  final Map<String, dynamic> shopData;
 const ShopProfileScreen({super.key, required this.shopData});
  // دالة مساعدة لفك تشفير وعرض الصور بأمان
  Widget _buildSafeImage(String imageString, {double width = double.infinity, double? height, BoxFit fit = BoxFit.cover}) {
    if (imageString.trim().isEmpty) {
      return Container(width: width, height: height, color: Colors.grey.shade300, child: const Icon(Icons.image_not_supported, color: Colors.grey, size: 50));
    }
    if (imageString.trim().startsWith('http')) {
      return Image.network(imageString.trim(), width: width, height: height, fit: fit, errorBuilder: (_, __, ___) => _errorImage(width, height));
    } else {
      try {
        String cleanBase64 = imageString.trim().replaceAll(RegExp(r'[^a-zA-Z0-9+/=]'), '');
        int pad = cleanBase64.length % 4;
        if (pad > 0) cleanBase64 += '=' * (4 - pad);
        return Image.memory(base64Decode(cleanBase64), width: width, height: height, fit: fit, errorBuilder: (_, __, ___) => _errorImage(width, height));
      } catch (e) { 
        return _errorImage(width, height); 
      }
    }
  }

  Widget _errorImage(double width, double? height) {
    return Container(width: width, height: height ?? 100, color: Colors.grey.shade200, child: const Icon(Icons.broken_image, color: Colors.grey));
  }

  // دالة لعرض الصورة بكامل الشاشة عند الضغط عليها
  void _showFullScreenImage(BuildContext context, String imageString) {
    if (imageString.trim().isEmpty) return;
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              panEnabled: true, minScale: 1, maxScale: 4,
              child: _buildSafeImage(imageString, fit: BoxFit.contain, height: MediaQuery.of(context).size.height * 0.7),
            ),
            Positioned(
              top: 10, right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(dialogCtx))
              )
            ),
          ],
        ),
      ),
    );
  }

  // دالة مساعدة لإنشاء كروت المعلومات أسفل الصفحة
  Widget _buildInfoCard(IconData icon, String label, String value, {bool isPhone = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5, offset: Offset(0, 2))],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10), 
            decoration: BoxDecoration(color: const Color(0xFF0083B0).withOpacity(0.1), shape: BoxShape.circle), 
            child: Icon(icon, color: const Color(0xFF0083B0), size: 28)
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87), textDirection: isPhone ? TextDirection.ltr : TextDirection.rtl),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 👇 دالة تسجيل الخروج الجديدة
  Future<void> _logout(BuildContext context) async {
    bool confirm = await showDialog(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl, 
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: const Row(
            children: [
              Icon(Icons.logout, color: Colors.red),
              SizedBox(width: 10),
              Text("تسجيل الخروج", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
            ],
          ), 
          content: const Text("هل أنت متأكد أنك تريد تسجيل الخروج من حسابك؟"), 
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text("إلغاء", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))), 
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red), 
              onPressed: () => Navigator.pop(dialogContext, true), 
              child: const Text("خروج", style: TextStyle(color: Colors.white))
            )
          ]
        )
      ),
    ) ?? false;

    if (confirm && context.mounted) {
      final prefs = await SharedPreferences.getInstance();
      // 🌟 إضافة مسح fcmToken من قاعدة البيانات لإيقاف إشعارات الأشباح 🌟
      try {
        String? currentPhone = prefs.getString('shop_phone') ?? shopData['phone'];
        if (currentPhone != null && currentPhone.isNotEmpty) {
          var shopQuery = await FirebaseFirestore.instance
              .collection('shops')
.where('phone', isEqualTo: currentPhone)              .limit(1)
              .get();

          if (shopQuery.docs.isNotEmpty) {
            await shopQuery.docs.first.reference.update({
              'fcmToken': FieldValue.delete(), 
            });
          }
        }
      } catch (e) {
        debugPrint("خطأ في مسح توكن الإشعارات: $e");
      }
    // 1. مسح رقم الهاتف والبيانات المؤقتة القديمة من الجهاز تماماً
      await FirebaseAuth.instance.signOut();
      await prefs.remove('shop_phone');
      await prefs.remove(RetailShopSession.loginUidKey);
      await prefs.remove('cached_shop_data');
      await prefs.remove('regionPrices');
      await prefs.remove('extraGovernorates');
      
      // 🌟 2. تدمير جميع الكلاسات من الذاكرة (RAM) بـ force: true لإنهاء حساب الشركة القديم تماماً
      Get.delete<OrdersController>(force: true);
      Get.delete<TraderOrdersController>(force: true);
     

      if (context.mounted) {
        Navigator.pushAndRemoveUntil(
          context, 
          MaterialPageRoute(builder: (context) => const SplashScreen()), 
          (route) => false
        );
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    String coverImage = shopData['shopImageUrl'] ?? '';
    String profileImage = shopData['ownerImageUrl'] ?? '';
    String ownerName = shopData['technicianName'] ?? 'بدون اسم';
int shopDues = (shopData['commissionDues'] ?? 0).toInt();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F7),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // الجزء العلوي: الغلاف والصورة الشخصية المتداخلة
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // 1. صورة الغلاف (واجهة المحل) بالخلفية
                  GestureDetector(
                    onTap: () => _showFullScreenImage(context, coverImage),
                    child: SizedBox(
                      height: 250,
                      width: double.infinity,
                      child: _buildSafeImage(coverImage),
                    ),
                  ),
                  
                  // 2. زر (سهم) الرجوع للخلف في الزاوية
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 10,
                    right: 15,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                        child: const Row(
                          children: [
                            Icon(Icons.arrow_back, color: Colors.white, size: 20),
                            SizedBox(width: 5),
                            Text("رجوع", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  
                  // 3. صورة صاحب المحل والاسم والتقييم (تظهر أمام الغلاف)
                  Positioned(
                    bottom: -80,
                    right: 20,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // الصورة الدائرية وتحتها التقييم
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => _showFullScreenImage(context, profileImage),
                              child: Container(
                                width: 105, height: 105,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 4),
                                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
                                  color: Colors.white,
                                ),
                                clipBehavior: Clip.hardEdge,
                                child: _buildSafeImage(profileImage),
                              ),
                            ),
                          
                          ],
                        ),
                        const SizedBox(width: 15),
                        
                        // اسم صاحب المحل بجانب الصورة الدائرية
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            ownerName,
                            style: const TextStyle(
                              fontSize: 22, 
                              fontWeight: FontWeight.bold, 
                              color: Colors.black, 
                              shadows: [Shadow(color: Colors.white70, blurRadius: 4, offset: Offset(1, 1))]
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 100), // مسافة لتعويض نزول الصورة الدائرية
              
              // كروت عرض بقية معلومات الحساب
             // كروت عرض بقية معلومات الحساب
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  children: [
                   AnimatedInvoiceWidget(
                      currentDues: shopDues,
                      creditLimit: 50000, 
                    ),
                    _buildInfoCard(Icons.store, "اسم الشركة", shopData['shopName'] ?? 'بدون اسم'),
                    _buildInfoCard(Icons.phone, "رقم هاتف الشركة", shopData['phone'] ?? 'بدون رقم', isPhone: true),
                    _buildInfoCard(Icons.location_on, "المحافظة", shopData['governorate'] ?? 'النجف'),
                    
                    const SizedBox(height: 20),
                    
                    // 👇 زر تسجيل الخروج هنا في الأسفل
                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade600,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                          elevation: 2,
                        ),
                        onPressed: () => _logout(context),
                        icon: const Icon(Icons.logout, color: Colors.white),
                        label: const Text("تسجيل الخروج من الحساب", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
             SizedBox(height: 30 + MediaQuery.of(context).padding.bottom),
            ],
          ),
        ),
      ),
    );
  }
}