import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import '../../controller/orders_controller.dart';

// 🌟 كلاس تنسيق الأرقام (الفوارز) نضعه هنا مرة واحدة ليتم استخدامه في الإضافة والتعديل
class ThousandsSeparatorInputFormatter extends TextInputFormatter {  
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) return newValue;
    String cleanText = newValue.text.replaceAll(RegExp(r'[^\d]'), '');
    if (cleanText.isEmpty) return newValue;
    String formatted = cleanText.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), 
      (Match m) => '${m[1]},'
    );
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

void showAddToolDialog(BuildContext context, String? category, OrdersController controller) {
  final TextEditingController toolNameCtrl = TextEditingController();
  final TextEditingController functionCtrl = TextEditingController();
  final TextEditingController priceCtrl = TextEditingController();
  final TextEditingController quantityCtrl = TextEditingController(); 
  final TextEditingController qualityCtrl = TextEditingController();
  final TextEditingController detailsCtrl = TextEditingController();

  File? selectedImage;
  bool showImageOptions = false;
  bool isPublishing = false;
  
  String currentMerchantType = controller.shopData['merchantType'] ?? 'هواتف';
  bool isInstallment = false;
  final TextEditingController installmentPriceCtrl = TextEditingController();
  final TextEditingController monthlyInstallmentCtrl = TextEditingController();

  // 🌟 متغيرات ميزة الترويج (تظهر للأجهزة فقط: الهواتف والكهربائيات) 🌟
  bool isPromoted = false;
  final TextEditingController promoRewardCtrl = TextEditingController(text: '1,000');
  final bool canUsePromo = category != 'اكسسوارات';

  Widget buildToolField(String hint, TextEditingController ctrl, {TextInputType type = TextInputType.text, int maxLines = 1, List<TextInputFormatter>? formatters, int? maxLength}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        textInputAction: type == TextInputType.multiline ? TextInputAction.newline : TextInputAction.done,
        minLines: 1, 
        maxLines: maxLines, 
        maxLength: maxLength, 
        textAlign: TextAlign.right,
        inputFormatters: formatters, 
        scrollPhysics: const BouncingScrollPhysics(), 
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF0083B0), width: 2)),
        ),
      ),
    );
  }   

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setState) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            title: Text(category == 'اكسسوارات' ? "إضافة اكسسوار جديد" : "إضافة جهاز جديد", style: const TextStyle(color: Color(0xFF0083B0), fontSize: 16, fontWeight: FontWeight.bold)),              
            contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("تفعيل الأقساط", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        Row(
                          children: [
                            Text(isInstallment ? "نعم" : "لا", style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0083B0))),
                            Switch(
                              value: isInstallment,
                              activeColor: const Color(0xFF0083B0),
                              onChanged: (val) {
                                setState(() => isInstallment = val);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 🌟 سويتش وحقل الترويج (للهواتف والكهربائيات) 🌟
                  if (canUsePromo) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isPromoted ? Colors.amber.shade50 : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isPromoted ? Colors.amber.shade600 : Colors.grey.shade300,
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Row(
                                  children: [
                                    Icon(Icons.campaign_rounded, color: Colors.orange, size: 22),
                                    SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        "هل تريد الترويج للجهاز؟",
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.black87),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isPromoted ? "نعم" : "لا",
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade800),
                                  ),
                                  Switch(
                                    value: isPromoted,
                                    activeColor: Colors.orange.shade800,
                                    onChanged: (val) => setState(() => isPromoted = val),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (isPromoted)
                            buildToolField(
                              "مبلغ المكافأة (د.ع) *",
                              promoRewardCtrl,
                              type: TextInputType.number,
                              formatters: [ThousandsSeparatorInputFormatter()],
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),

                  GestureDetector(
                    onTap: () {
                      if (selectedImage == null) setState(() => showImageOptions = !showImageOptions);
                    },
                    child: Container(
                      height: 140, width: double.infinity,
                      decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: selectedImage == null ? Colors.red.shade300 : Colors.grey.shade300, width: 1.5)),
                      child: selectedImage != null
                          ? Stack(fit: StackFit.expand, children: [
                              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(selectedImage!, fit: BoxFit.contain)), 
                              Positioned(top: 5, left: 5, child: InkWell(onTap: () => setState(() => selectedImage = null), child: Container(padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle), child: const Icon(Icons.close, color: Colors.white, size: 16))))
                            ])
                          : showImageOptions
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly, 
                                  children: [
                                    InkWell(
                                      onTap: () async { 
                                        final pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 60, maxWidth: 800); 
                                        if (pickedFile != null) setState(() { selectedImage = File(pickedFile.path); showImageOptions = false; }); 
                                      }, 
                                      child: const Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.photo_library, color: Colors.blue, size: 30), SizedBox(height: 5), Text("استوديو", style: TextStyle(color: Colors.blue, fontSize: 12))])
                                    ), 
                                    Container(width: 1, height: 50, color: Colors.grey.shade300), 
                                    InkWell(
                                      onTap: () async { 
                                        final pickedFile = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 60, maxWidth: 800); 
                                        if (pickedFile != null) setState(() { selectedImage = File(pickedFile.path); showImageOptions = false; }); 
                                      }, 
                                      child: const Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.camera_alt, color: Colors.green, size: 30), SizedBox(height: 5), Text("كاميرا", style: TextStyle(color: Colors.green, fontSize: 12))])
                                    )
                                  ]
                                )
                              : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.camera_alt_outlined, size: 28, color: Colors.red), SizedBox(height: 5), Text("التقاط صورة (إجباري)", style: TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold))]),
                    ),
                  ),
                  const SizedBox(height: 15),

                  buildToolField(category == 'اكسسوارات' ? "اسم الاكسسوار *" : "اسم الجهاز *", toolNameCtrl),                    
                  buildToolField("سعر النقد *", priceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  buildToolField("عدد القطع المتوفر *", quantityCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  
                  if (isInstallment) ...[
                    buildToolField("سعر القطعة بالأقساط *", installmentPriceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                    buildToolField("القسط الشهري *", monthlyInstallmentCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  ],
                  
                  buildToolField("تفاصيل أخرى (اختياري)", detailsCtrl, type: TextInputType.multiline, maxLines: 3, maxLength: 75),          
                ],
              ),
            ),
            actionsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: isPublishing ? null : () => Navigator.pop(ctx),
                    child: Text("إغلاق", style: TextStyle(color: isPublishing ? Colors.grey.shade400 : Colors.grey, fontWeight: FontWeight.bold))
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0083B0), 
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: isPublishing ? null : () async {
                      final int promoAmount = (canUsePromo && isPromoted)
                          ? (int.tryParse(promoRewardCtrl.text.replaceAll(',', '').trim()) ?? 0)
                          : 0;

                      if (selectedImage == null ||
                          toolNameCtrl.text.trim().isEmpty ||
                          priceCtrl.text.trim().isEmpty ||
                          quantityCtrl.text.trim().isEmpty ||
                          (canUsePromo && isPromoted && promoAmount <= 0)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("عذراً، يجب إرفاق الصورة وملء جميع الحقول الإجبارية (ومبلغ الترويج إن فُعّل)!"),
                            backgroundColor: Colors.red,
                          ),
                        );
                        return;
                      } 
                      
                      String detailsText = detailsCtrl.text.trim();
                      List<String> blockedLocationWords = ['موقعي', 'شارع', 'محلي', 'عنوان', 'عنواني', 'مكاني', 'مكان', 'منطقتي', 'محافظة', 'قضاء', 'ناحية', 'بالقرب من'];
                      for (String word in blockedLocationWords) {
                        if (detailsText.contains(word)) {
                          Get.snackbar('تنبيه أمني', 'عذراً، الكلمة "$word" محظورة يرجى حذفها.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                      }

                      String textForCheck = detailsText.replaceAllMapped(RegExp(r'([0-9٠-٩])[\s\-\.\,\/\_\+\*\(\)\:]+(?=[0-9٠-٩])'), (Match m) => m.group(1)!);
                      Iterable<Match> matches = RegExp(r'[0-9٠-٩]+').allMatches(textForCheck);
                      for (final match in matches) {
                        String numStr = match.group(0)!;
                        if (numStr.length > 8) {
                          Get.snackbar('تنبيه أمني', 'محاولة غير صالحة! يمنع كتابة أرقام الهواتف أو الأرقام الطويلة حتى وإن تم تقطيعها.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                        if (numStr.length > 1 && (numStr.startsWith('0') || numStr.startsWith('٠'))) {
                          Get.snackbar('تنبيه أمني', 'محاولة غير صالحة! يمنع كتابة أرقام تبدأ بصفر.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                      }
                      
                      setState(() => isPublishing = true); 

                      try {
                        String imageUrl = "";
                        String fileName = 'tools_images/${DateTime.now().millisecondsSinceEpoch}.jpg';
                        Reference storageRef = FirebaseStorage.instance.ref().child(fileName);
                        
                        await storageRef.putFile(selectedImage!).timeout(const Duration(seconds: 30)); 
                        imageUrl = await storageRef.getDownloadURL();

                        String uniqueToolId = DateTime.now().millisecondsSinceEpoch.toString();
                        String shopName = controller.shopData['name'] ?? controller.shopData['shopName'] ?? "مكتب صيانة"; 
                        String phoneNumber = controller.shopData['phone'] ?? controller.shopPhone; 
                        String shopLogo = controller.shopData['ownerImageUrl'] ?? controller.shopData['shopImageUrl'] ?? "";                          
                        String shopGov = controller.shopData['governorate'] ?? 'النجف';
                        int quantityAsInt = int.tryParse(quantityCtrl.text.replaceAll(',', '').trim()) ?? 0;
                        
                        String targetCategoryName = currentMerchantType.contains('كهربائيات') ? 'كهربائيات' : 'الأجهزة ';                  

                        Map<String, dynamic> unifiedData = {
                          'companyId': FirebaseAuth.instance.currentUser?.uid ?? '',
                          'inventoryDocId': 'tools_section',
                          'partId': uniqueToolId, 
                          'toolId': uniqueToolId, 
                          'phoneName': targetCategoryName, 
                          'company': targetCategoryName,
                          'partName': toolNameCtrl.text.trim(), 
                          'toolName': toolNameCtrl.text.trim(), 
                          'price': priceCtrl.text.replaceAll(',', '').trim(),                            
                          'quantity': quantityAsInt,
                          'isAccessory': category == 'اكسسوارات',
                          'isInstallment': isInstallment,
                          'installmentPrice': isInstallment ? installmentPriceCtrl.text.replaceAll(',', '').trim() : "0",
                          'monthlyInstallment': isInstallment ? monthlyInstallmentCtrl.text.replaceAll(',', '').trim() : "0",
                          'monthsCount': (isInstallment && (double.tryParse(monthlyInstallmentCtrl.text.replaceAll(',', '').trim()) ?? 0) > 0) 
                              ? ((double.tryParse(installmentPriceCtrl.text.replaceAll(',', '').trim()) ?? 0) / (double.tryParse(monthlyInstallmentCtrl.text.replaceAll(',', '').trim()) ?? 0)).ceil() 
                              : 0,
                          'quality': qualityCtrl.text.trim(),
                          'function': functionCtrl.text.trim(),
                          'details': detailsCtrl.text.trim(),
                          'imagePath': imageUrl, 
                          'shopName': shopName,
                          'shopLogo': shopLogo, 
                          'phoneNumber': phoneNumber,
                          'createdAt': FieldValue.serverTimestamp(),
                          'publishedAt': FieldValue.serverTimestamp(),
                          // 🌟 بيانات الترويج والمشاركين 🌟
                          'isPromoted': canUsePromo && isPromoted && promoAmount > 0,
                          'promoReward': (canUsePromo && isPromoted) ? promoAmount : 0,
                          'sharedByUsers': <String>[],
                        };

                        await FirebaseFirestore.instance.collection('tools_inventory').doc(uniqueToolId).set(unifiedData).timeout(const Duration(seconds: 30));
                        await FirebaseFirestore.instance.collection('market_offers').doc(uniqueToolId).set(unifiedData).timeout(const Duration(seconds: 30));
                        
                        await FirebaseFirestore.instance.collection('spare_parts_new').doc(uniqueToolId).set({
                          'model_name': targetCategoryName,
                          'part_type': toolNameCtrl.text.trim(), 
                          'price': int.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0,                            
                          'governorate': shopGov,
                          'supplier': shopName,
                          'quality': qualityCtrl.text.trim(),
                          'imagePath': imageUrl,
                          'isAccessory': category == 'اكسسوارات', 
                          'isPromoted': canUsePromo && isPromoted && promoAmount > 0,
                          'promoReward': (canUsePromo && isPromoted) ? promoAmount : 0,
                          'sharedByUsers': <String>[],
                          'createdAt': FieldValue.serverTimestamp(),
                        }).timeout(const Duration(seconds: 30));

                        if (context.mounted) {
                          Navigator.pop(ctx); 
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(category == 'اكسسوارات' ? "تم إضافة الاكسسوار ونشره بنجاح!" : "تم إضافة الجهاز ونشره بنجاح!"), backgroundColor: Colors.green));                          
                        }
                      } catch (e) {
                        if (context.mounted) {
                          setState(() => isPublishing = false); 
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("فشل النشر: $e"), backgroundColor: Colors.red));
                        }
                      }
                    },
                    child: isPublishing 
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                        : const Text("حفظ ونشر", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              )
            ],
          ),
        );
      }
    ),
  );
}