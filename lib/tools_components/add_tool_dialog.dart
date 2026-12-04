import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import '../../controller/orders_controller.dart';
import 'ai_phone_catalog_specs.dart';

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
List<String> generateSearchKeywords(String text) {
  final Set<String> keywords = {};
  final String normalized = text
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .trim();

  if (normalized.isEmpty) return [];

  final List<String> words = normalized.split(RegExp(r'\s+'));
  for (final word in words) {
    if (word.isEmpty) continue;
    keywords.add(word);
    String prefix = '';
    for (int i = 0; i < word.length; i++) {
      prefix += word[i];
      if (prefix.length >= 2) {
        keywords.add(prefix);
      }
    }
  }
  return keywords.toList();
}

Map<String, dynamic> offerSearchFields({
  required String name,
  required String brand,
  required String model,
  required String capacity,
  String details = '',
  String? ram,
  String? internalStorage,
}) {
  final attributes = {
    'brand': brand.trim(),
    'model': model.trim(),
    // Keep phone storage readable by existing catalog consumers.
    'capacity': (internalStorage ?? capacity).trim(),
    if (ram != null) 'ram': ram.trim(),
    if (internalStorage != null) 'internalStorage': internalStorage.trim(),
  };
  final terms = attributes.values.toSet().join(' ').replaceAllMapped(
    RegExp(r'[٠-٩۰-۹]'),
    (match) {
      final digit = match[0]!.codeUnitAt(0);
      return (digit - (digit >= 0x6f0 ? 0x6f0 : 0x660)).toString();
    },
  );
  final keywords = {
    ...generateSearchKeywords(name),
    ...generateSearchKeywords(terms),
    ...generateSearchKeywords(terms.replaceAll(
      RegExp(r'[^\p{L}0-9]+', unicode: true),
      ' ',
    )),
    if (internalStorage != null)
      ...AiPhoneCatalogSpecs.fromOffer({
        ...attributes,
        'toolName': name,
        'details': details,
      }).indexedKeys,
  };
  return {...attributes, 'searchKeywords': keywords.toList()};
}

Widget offerSearchInput({
  required String label,
  required String example,
  required ValueChanged<String> onChanged,
  String initialValue = '',
}) {
  return Padding(
    key: ValueKey(label),
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      initialValue: initialValue,
      onChanged: onChanged,
      textAlign: TextAlign.right,
      textInputAction: TextInputAction.next,
      maxLength: 60,
      decoration: InputDecoration(
        labelText: '$label (اختياري)',
        hintText: 'مثال: $example',
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0083B0), width: 2),
        ),
      ),
    ),
  );
}

void showAddToolDialog(BuildContext context, String? category, OrdersController controller) {
  final TextEditingController toolNameCtrl = TextEditingController();
  final TextEditingController functionCtrl = TextEditingController();
  final TextEditingController priceCtrl = TextEditingController();
  final TextEditingController quantityCtrl = TextEditingController(); 
  final TextEditingController qualityCtrl = TextEditingController();
  final TextEditingController detailsCtrl = TextEditingController();
  String brand = '';
  String model = '';
  String capacity = '';
  String ram = '';
  String internalStorage = '';

  File? selectedImage;
  bool showImageOptions = false;
  bool isPublishing = false;
  
  // 🌟 0 = هاتف، 1 = جهاز كهربائي، 2 = اكسسوار 🌟
  int selectedTypeIndex = switch (category) {
    'كهربائيات' => 1,
    'اكسسوارات' => 2,
    _ => 0,
  };
  bool isInstallment = false;
  final TextEditingController installmentPriceCtrl = TextEditingController();
  final TextEditingController monthlyInstallmentCtrl = TextEditingController();

  // 🌟 متغيرات ميزة الترويج (تظهر للأجهزة فقط: الهواتف والكهربائيات) 🌟
  bool isPromoted = false;
  final TextEditingController promoRewardCtrl = TextEditingController(text: '1,000');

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
        final bool isPhoneSelected = selectedTypeIndex == 0;
        final bool isAccessorySelected = selectedTypeIndex == 2;
        final bool isApplianceSelected = selectedTypeIndex == 1;
        final bool canUsePromo = !isAccessorySelected;

        Widget buildTypeBtn(int index, String label, IconData icon) {
          final bool isSelected = selectedTypeIndex == index;
          return Expanded(
            child: InkWell(
              onTap: () {
                setState(() {
                  selectedTypeIndex = index;
                  if (index == 2) isPromoted = false;
                });
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0083B0) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF0083B0) : Colors.grey.shade300,
                    width: 1.2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: isSelected ? Colors.white : Colors.black54),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            insetPadding: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            title: Text(
              isAccessorySelected ? "إضافة اكسسوار جديد" : "إضافة جهاز جديد",
              style: const TextStyle(color: Color(0xFF0083B0), fontSize: 16, fontWeight: FontWeight.bold),
            ),
            contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 5),
            content: SizedBox(
              width: double.maxFinite,
              height: double.maxFinite,
              child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 🌟 الأزرار الثلاثة في الأعلى لتحديد نوع السلعة 🌟
                  Row(
                    children: [
                      buildTypeBtn(0, "هاتف", Icons.phone_android),
                      const SizedBox(width: 6),
                      buildTypeBtn(1, "جهاز كهربائي", Icons.kitchen),
                      const SizedBox(width: 6),
                      buildTypeBtn(2, "اكسسوار", Icons.headphones),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 🌟 سطر واحد: عن اليمين الترويج وعن اليسار الأقساط 🌟
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // عن اليمين: الترويج (للهواتف والكهربائيات فقط)
                        if (canUsePromo)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.campaign_rounded, color: Colors.orange, size: 20),
                              const SizedBox(width: 4),
                              const Text("ترويج", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                              Transform.scale(
                                scale: 0.85,
                                child: Switch(
                                  value: isPromoted,
                                  activeColor: Colors.orange.shade800,
                                  onChanged: (val) => setState(() => isPromoted = val),
                                ),
                              ),
                            ],
                          )
                        else
                          const SizedBox.shrink(),

                        // عن اليسار: الأقساط
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text("أقساط", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                            Transform.scale(
                              scale: 0.85,
                              child: Switch(
                                value: isInstallment,
                                activeColor: const Color(0xFF0083B0),
                                onChanged: (val) => setState(() => isInstallment = val),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // حقل مبلغ المكافأة يظهر فقط عند تفعيل الترويج
                  if (canUsePromo && isPromoted)
                    buildToolField(
                      "مبلغ مكافأة الترويج (د.ع) *",
                      promoRewardCtrl,
                      type: TextInputType.number,
                      formatters: [ThousandsSeparatorInputFormatter()],
                    ),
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

                  buildToolField(
                    isAccessorySelected
                        ? "اسم الاكسسوار * (مثال: شاحن سريع 67W)"
                        : (isApplianceSelected
                            ? "اسم الجهاز * (مثال: سبلت كري 2 طن انفيرتر)"
                            : "اسم الجهاز * (مثال: Samsung A55 256GB)"),
                    toolNameCtrl,
                  ),
                  offerSearchInput(
                    label: 'الماركة',
                    example: isAccessorySelected ? 'Anker' : (isApplianceSelected ? 'كري' : 'Samsung'),
                    onChanged: (value) => brand = value,
                  ),
                  offerSearchInput(
                    label: 'رقم الموديل الكامل',
                    example: isAccessorySelected ? 'A2013' : (isApplianceSelected ? 'GWH18AGD-K6DNA1A' : 'SM-A556E'),
                    onChanged: (value) => model = value,
                  ),
                  if (isPhoneSelected) ...[
                    offerSearchInput(
                      label: 'الذاكرة العشوائية (RAM)',
                      example: '8 GB',
                      initialValue: ram,
                      onChanged: (value) => ram = value,
                    ),
                    offerSearchInput(
                      label: 'الذاكرة الداخلية',
                      example: '256 GB',
                      initialValue: internalStorage,
                      onChanged: (value) => internalStorage = value,
                    ),
                  ] else
                    offerSearchInput(
                      label: 'السعة أو المقاس',
                      example: isApplianceSelected ? 'طن ونص أو 7 كيلو' : '67 W',
                      initialValue: capacity,
                      onChanged: (value) => capacity = value,
                    ),
                  buildToolField("سعر النقد *", priceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  buildToolField("عدد القطع المتوفر *", quantityCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  
                  if (isInstallment) ...[
                    buildToolField("سعر القطعة بالأقساط *", installmentPriceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                    buildToolField("القسط الشهري *", monthlyInstallmentCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  ],
                  
                  buildToolField(
                    isAccessorySelected
                        ? "تفاصيل أخرى (اختياري: اللون، الضمان، التوافق...)"
                        : (isApplianceSelected
                            ? "تفاصيل أخرى (اختياري: الحجم، الضمان، شامل التنصيب، يعمل على المولدة...)"
                            : "تفاصيل أخرى (اختياري: الرام، الذاكرة، اللون، الضمان...)"),
                    detailsCtrl,
                    type: TextInputType.multiline,
                    maxLines: 3,
                    maxLength: 250,
                  ),          
                ],
              ),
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
                      
                      // 🌟 التحقق من حقول الأقساط وسؤال التاجر عن طريقة النشر 🌟
                      String publishMode = 'cash_only';
                      if (isInstallment) {
                        if (installmentPriceCtrl.text.trim().isEmpty || monthlyInstallmentCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("يرجى ملء سعر الأقساط والقسط الشهري!"), backgroundColor: Colors.red),
                          );
                          return;
                        }

                        final String? choice = await showDialog<String>(
                          context: context,
                          builder: (choiceCtx) => Directionality(
                            textDirection: TextDirection.rtl,
                            child: AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                              title: const Text(
                                "اختر طريقة النشر",
                                style: TextStyle(color: Color(0xFF0083B0), fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              content: const Text(
                                "هل تريد نشر هذا المنتج بالنقد والأقساط معاً (بمخزون متزامن) أم بالأقساط فقط؟",
                                style: TextStyle(fontSize: 14),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(choiceCtx, null),
                                  child: const Text("إلغاء", style: TextStyle(color: Colors.grey)),
                                ),
                                OutlinedButton(
                                  onPressed: () => Navigator.pop(choiceCtx, 'installment_only'),
                                  child: const Text("أقساط فقط", style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0)),
                                  onPressed: () => Navigator.pop(choiceCtx, 'both'),
                                  child: const Text("نقد وأقساط معاً", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                        );

                        if (choice == null) return;
                        publishMode = choice;
                      }

                      setState(() => isPublishing = true);

                      try {
                        String imageUrl = "";
                        String fileName = 'tools_images/${DateTime.now().millisecondsSinceEpoch}.jpg';
                        Reference storageRef = FirebaseStorage.instance.ref().child(fileName);
                        
                        await storageRef.putFile(selectedImage!).timeout(const Duration(seconds: 30)); 
                        imageUrl = await storageRef.getDownloadURL();

                        final String baseId = DateTime.now().millisecondsSinceEpoch.toString();
                        final String syncGroupId = publishMode == 'both' ? 'sync_$baseId' : '';
                        String shopName = controller.shopData['name'] ?? controller.shopData['shopName'] ?? "مكتب صيانة"; 
                        String phoneNumber = controller.shopData['phone'] ?? controller.shopPhone; 
                        String shopLogo = controller.shopData['ownerImageUrl'] ?? controller.shopData['shopImageUrl'] ?? "";                          
                        String shopGov = controller.shopData['governorate'] ?? 'النجف';
                        int quantityAsInt = int.tryParse(quantityCtrl.text.replaceAll(',', '').trim()) ?? 0;
                        String targetCategoryName = isApplianceSelected ? 'كهربائيات' : 'الأجهزة ';

                        final name = toolNameCtrl.text.trim();
                        final searchFields = offerSearchFields(
                          name: name,
                          brand: brand,
                          model: model,
                          capacity: capacity,
                          details: detailsCtrl.text.trim(),
                          ram: isPhoneSelected ? ram : null,
                          internalStorage: isPhoneSelected ? internalStorage : null,
                        );

                        final firestore = FirebaseFirestore.instance;
                        final batch = firestore.batch();

                        void stageListing({required String docId, required bool asInstallment}) {
                          final int months = (asInstallment && (double.tryParse(monthlyInstallmentCtrl.text.replaceAll(',', '').trim()) ?? 0) > 0)
                              ? ((double.tryParse(installmentPriceCtrl.text.replaceAll(',', '').trim()) ?? 0) /
                                      (double.tryParse(monthlyInstallmentCtrl.text.replaceAll(',', '').trim()) ?? 0))
                                  .ceil()
                              : 0;

                          Map<String, dynamic> unifiedData = {
                            'companyId': FirebaseAuth.instance.currentUser?.uid ?? '',
                            'inventoryDocId': 'tools_section',
                            'partId': docId,
                            'toolId': docId,
                            if (syncGroupId.isNotEmpty) 'syncGroupId': syncGroupId,
                            'phoneName': targetCategoryName,
                            'company': targetCategoryName,
                            'partName': name,
                            'toolName': name,
                            ...searchFields,
                            'price': priceCtrl.text.replaceAll(',', '').trim(),
                            'quantity': quantityAsInt,
                            'isAccessory': isAccessorySelected,
                            'isInstallment': asInstallment,
                            'installmentPrice': asInstallment ? installmentPriceCtrl.text.replaceAll(',', '').trim() : "0",
                            'monthlyInstallment': asInstallment ? monthlyInstallmentCtrl.text.replaceAll(',', '').trim() : "0",
                            'monthsCount': months,
                            'quality': qualityCtrl.text.trim(),
                            'function': functionCtrl.text.trim(),
                            'details': detailsCtrl.text.trim(),
                            'imagePath': imageUrl,
                            'shopName': shopName,
                            'shopLogo': shopLogo,
                            'phoneNumber': phoneNumber,
                            'governorate': shopGov,
                            'createdAt': FieldValue.serverTimestamp(),
                            'publishedAt': FieldValue.serverTimestamp(),
                            'isPromoted': canUsePromo && isPromoted && promoAmount > 0,
                            'promoReward': (canUsePromo && isPromoted) ? promoAmount : 0,
                            'sharedByUsers': <String>[],
                          };

                          batch.set(firestore.collection('tools_inventory').doc(docId), unifiedData);
                          batch.set(firestore.collection('market_offers').doc(docId), unifiedData);
                          batch.set(firestore.collection('spare_parts_new').doc(docId), {
                            'model_name': targetCategoryName,
                            'part_type': name,
                            'price': int.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0,
                            'governorate': shopGov,
                            'supplier': shopName,
                            'quality': qualityCtrl.text.trim(),
                            'imagePath': imageUrl,
                            'isAccessory': isAccessorySelected,
                            'isInstallment': asInstallment,
                            'isPromoted': canUsePromo && isPromoted && promoAmount > 0,
                            'promoReward': (canUsePromo && isPromoted) ? promoAmount : 0,
                            'sharedByUsers': <String>[],
                            'createdAt': FieldValue.serverTimestamp(),
                          });
                        }

                        if (publishMode == 'both') {
                          stageListing(docId: '${baseId}_cash', asInstallment: false);
                          stageListing(docId: '${baseId}_inst', asInstallment: true);
                        } else {
                          stageListing(docId: baseId, asInstallment: publishMode == 'installment_only');
                        }
                        await batch.commit().timeout(const Duration(seconds: 30));

                        if (context.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                publishMode == 'both'
                                    ? "تم النشر بالنقد والأقساط معاً ومزامنة المخزون بنجاح!"
                                    : (isAccessorySelected ? "تم إضافة الاكسسوار ونشره بنجاح!" : "تم إضافة الجهاز ونشره بنجاح!"),
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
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
