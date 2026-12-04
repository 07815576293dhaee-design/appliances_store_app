import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../controller/orders_controller.dart';
import 'add_tool_dialog.dart'; // 🌟 استدعاء كلاس ThousandsSeparatorInputFormatter

void showEditToolDialog(BuildContext context, Map<String, dynamic> tool, String docId, String? category, OrdersController controller) {  
  String formatInitialNumber(dynamic value) {
    if (value == null) return '';
    String str = value.toString().replaceAll(',', '');
    if (str.isEmpty || str == '0') return ''; 
    return str.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},');
  }

  Widget buildSafeImage(String imageUrl, {BoxFit fit = BoxFit.cover}) {
    if (imageUrl.isEmpty) return const Icon(Icons.broken_image, color: Colors.grey);
    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: fit,
      placeholder: (context, url) => const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2)),
      errorWidget: (context, url, error) => const Icon(Icons.broken_image, color: Colors.grey),
    );
  }

  final TextEditingController toolNameCtrl = TextEditingController(text: tool['toolName'] ?? tool['partName']);
  final TextEditingController functionCtrl = TextEditingController(text: tool['function']);
  final TextEditingController priceCtrl = TextEditingController(text: formatInitialNumber(tool['price']));
  final TextEditingController quantityCtrl = TextEditingController(text: formatInitialNumber(tool['quantity']));
  final TextEditingController qualityCtrl = TextEditingController(text: tool['quality']);
  final TextEditingController detailsCtrl = TextEditingController(text: tool['details']);
  String brand = (tool['brand'] ?? '').toString();
  String model = (tool['model'] ?? '').toString();
  String capacity = (tool['capacity'] ?? '').toString();
  String ram = (tool['ram'] ?? '').toString();
  final initialInternalStorage = (tool['internalStorage'] ?? tool['capacity'] ?? '').toString();
  String internalStorage = initialInternalStorage;
  final isAccessory = tool['isAccessory'] == true || category == 'اكسسوارات';
  final isAppliance = tool['phoneName']?.toString().trim() == 'كهربائيات' ||
      category?.trim() == 'كهربائيات';
  final isPhone = !isAccessory && !isAppliance;

  File? newSelectedImage;
  bool isPublishing = false;
  String currentImageUrl = tool['imagePath'] ?? '';

  bool isInstallment = tool['isInstallment'] ?? false;
  String currentMerchantType = controller.shopData['merchantType'] ?? 'هواتف';
  final TextEditingController installmentPriceCtrl = TextEditingController(text: formatInitialNumber(tool['installmentPrice']));
  final TextEditingController monthlyInstallmentCtrl = TextEditingController(text: formatInitialNumber(tool['monthlyInstallment']));

  // 🌟 متغيرات الترويج عند التعديل 🌟
  bool isPromoted = tool['isPromoted'] == true;
  String initialPromo = formatInitialNumber(tool['promoReward']);
  final TextEditingController promoRewardCtrl = TextEditingController(
    text: initialPromo.isNotEmpty ? initialPromo : '1,000',
  );
  final bool canUsePromo = (category != 'اكسسوارات') && (tool['isAccessory'] != true);

  Widget buildEditField(String hint, TextEditingController ctrl, {TextInputType type = TextInputType.text, int maxLines = 1, List<TextInputFormatter>? formatters, int? maxLength}) {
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
          labelText: hint,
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
            title: Text(category == 'اكسسوارات' ? "تعديل بيانات الاكسسوار" : "تعديل بيانات الجهاز", style: const TextStyle(color: Color(0xFF0083B0), fontSize: 16, fontWeight: FontWeight.bold)),              
            contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 140, width: double.infinity,
                    decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300, width: 1.5)),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: newSelectedImage != null 
                              ? Image.file(newSelectedImage!, fit: BoxFit.contain)
                              : buildSafeImage(currentImageUrl, fit: BoxFit.contain),
                        ),
                        Positioned(
                          bottom: 5, right: 5,
                          child: InkWell(
                            onTap: () async {
                              final pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 60, maxWidth: 800);
                              if (pickedFile != null) setState(() => newSelectedImage = File(pickedFile.path));
                            },
                            child: Container(padding: const EdgeInsets.all(8), decoration: const BoxDecoration(color: Color(0xFF0083B0), shape: BoxShape.circle), child: const Icon(Icons.edit, color: Colors.white, size: 18)),
                          )
                        )
                      ]
                    ),
                  ),
                  const SizedBox(height: 15),

                  buildEditField(category == 'اكسسوارات' ? "اسم الاكسسوار *" : "اسم الجهاز *", toolNameCtrl),
                  offerSearchInput(
                    label: 'الماركة',
                    example: isAccessory ? 'Anker' : (isAppliance ? 'كري' : 'Samsung'),
                    initialValue: brand,
                    onChanged: (value) => brand = value,
                  ),
                  offerSearchInput(
                    label: 'رقم الموديل الكامل',
                    example: isAccessory ? 'A2013' : (isAppliance ? 'GWH18AGD-K6DNA1A' : 'SM-A556E'),
                    initialValue: model,
                    onChanged: (value) => model = value,
                  ),
                  if (isPhone) ...[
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
                      example: isAppliance ? 'طن ونص أو 7 كيلو' : '67 W',
                      initialValue: capacity,
                      onChanged: (value) => capacity = value,
                    ),
                  buildEditField("سعر النقد *", priceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  buildEditField("العدد المتوفر *", quantityCtrl, type: TextInputType.number),
                  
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
                  if (isInstallment) ...[
                    buildEditField("سعر القطعة بالأقساط *", installmentPriceCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                    buildEditField("القسط الشهري *", monthlyInstallmentCtrl, type: TextInputType.number, formatters: [ThousandsSeparatorInputFormatter()]),
                  ],

                  // 🌟 قسم تعديل الترويج والمكافأة 🌟
                  if (canUsePromo) ...[
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 6.0),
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
                                        "تفعيل الترويج للجهاز",
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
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
                            buildEditField(
                              "مبلغ المكافأة للمروج (د.ع) *",
                              promoRewardCtrl,
                              type: TextInputType.number,
                              formatters: [ThousandsSeparatorInputFormatter()],
                            ),
                        ],
                      ),
                    ),
                  ],

                  buildEditField("تفاصيل أخرى ", detailsCtrl, type: TextInputType.multiline, maxLines: 3, maxLength: 75),
                ],
              ),
            ), 
            actionsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(onPressed: isPublishing ? null : () => Navigator.pop(ctx), child: Text("إلغاء", style: TextStyle(color: isPublishing ? Colors.grey.shade400 : Colors.grey, fontWeight: FontWeight.bold))),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0083B0), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                    onPressed: isPublishing ? null : () async {
                      if (toolNameCtrl.text.trim().isEmpty || priceCtrl.text.trim().isEmpty || quantityCtrl.text.trim().isEmpty) {
                         Get.snackbar('تنبيه', 'يجب ملء جميع الحقول الإجبارية', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                         return;
                      }

                      double priceNum = double.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0;
                      if (priceNum <= 0) {
                          Get.snackbar('تنبيه', 'سعر النقد يجب أن يكون أكثر من صفر', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                          return;
                      }

                      int monthsCount = 0;
                      if (isInstallment) {
                          if (installmentPriceCtrl.text.trim().isEmpty || monthlyInstallmentCtrl.text.trim().isEmpty) {
                              Get.snackbar('تنبيه', 'يجب ملء حقول الأقساط بشكل كامل', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                              return;
                          }

                          double instPriceNum = double.tryParse(installmentPriceCtrl.text.replaceAll(',', '').trim()) ?? 0;
                          double monthlyInstNum = double.tryParse(monthlyInstallmentCtrl.text.replaceAll(',', '').trim()) ?? 0;

                          if (instPriceNum <= 0) {
                              Get.snackbar('تنبيه', 'سعر القطعة بالأقساط يجب أن يكون أكثر من صفر', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                              return;
                          }
                          if (monthlyInstNum <= 0) {
                              Get.snackbar('تنبيه', 'القسط الشهري يجب أن يكون أكثر من صفر', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                              return;
                          }

                          monthsCount = (instPriceNum / monthlyInstNum).ceil();
                          if (monthsCount > 100) {
                              Get.snackbar('تنبيه', 'عدد الأشهر لا يمكن أن يتجاوز 100 شهر (العدد الحالي: $monthsCount شهر)', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white);
                              return;
                          }
                      }

                      String detailsText = detailsCtrl.text.trim();
                      List<String> blockedLocationWords = ['موقعي', 'شارع', 'محلي', 'عنوان', 'عنواني', 'مكاني', 'مكان', 'منطقتي', 'محافظة', 'قضاء', 'ناحية', 'بالقرب من'];
                      for (String word in blockedLocationWords) {
                        if (detailsText.contains(word)) {
                          Get.snackbar('تنبيه أمني', 'عذراً، الكلمة "$word" محظورة لأنها تدل على الموقع. يرجى حذفها.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                      }

                      String textForCheck = detailsText.replaceAllMapped(RegExp(r'([0-9٠-٩])[\s\-\.\,\/\_\+\*\(\)\:]+(?=[0-9٠-٩])'), (Match m) => m.group(1)!);
                      Iterable<Match> matches = RegExp(r'[0-9٠-٩]+').allMatches(textForCheck);
                      for (final match in matches) {
                        String numStr = match.group(0)!;
                        if (numStr.length > 8) {
                          Get.snackbar('تنبيه أمني', 'الرقم "$numStr" محظور. لا يمكن كتابة أكثر من 8 أرقام متتالية.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                        if (numStr.length > 1 && (numStr.startsWith('0') || numStr.startsWith('٠'))) {
                          Get.snackbar('تنبيه أمني', 'محاولة غير صالحة! يمنع كتابة أرقام تبدأ بصفر.', backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(10), icon: const Icon(Icons.block, color: Colors.white));
                          return; 
                        }
                      }

                      setState(() => isPublishing = true); 

                      try {
                        String finalImageUrl = currentImageUrl;
                        if (newSelectedImage != null) {
                          String fileName = 'tools_images/${DateTime.now().millisecondsSinceEpoch}.jpg';
                          Reference storageRef = FirebaseStorage.instance.ref().child(fileName);
                          await storageRef.putFile(newSelectedImage!).timeout(const Duration(seconds: 30)); 
                          finalImageUrl = await storageRef.getDownloadURL();
                        }

                        int quantityAsInt = int.tryParse(quantityCtrl.text.replaceAll(',', '').trim()) ?? 0;
                        String targetCategoryName = currentMerchantType.contains('كهربائيات') ? 'كهربائيات' : 'الأجهزة ';

                        final int updatedPromoAmount = (canUsePromo && isPromoted)
                            ? (int.tryParse(promoRewardCtrl.text.replaceAll(',', '').trim()) ?? 0)
                            : 0;

                        final currentName = toolNameCtrl.text.trim();
                        final searchFields = offerSearchFields(
                          name: currentName,
                          brand: brand,
                          model: model,
                          capacity: capacity,
                          details: detailsText,
                          ram: isPhone ? ram : null,
                          internalStorage: isPhone ? internalStorage : null,
                        );
                        final updatedData = <String, dynamic>{
                          'partName': currentName,
                          'toolName': currentName,
                          ...searchFields,
                          'price': priceCtrl.text.replaceAll(',', '').trim(),
                          'quantity': quantityAsInt,
                          'quality': qualityCtrl.text.trim(),
                          'function': functionCtrl.text.trim(),
                          'details': detailsCtrl.text.trim(),
                          'isAccessory': category == 'اكسسوارات',
                          'isInstallment': isInstallment,
                          'installmentPrice': isInstallment ? installmentPriceCtrl.text.replaceAll(',', '').trim() : "0",
                          'monthlyInstallment': isInstallment ? monthlyInstallmentCtrl.text.replaceAll(',', '').trim() : "0",
                          'monthsCount': monthsCount,
                          'isPromoted': canUsePromo && isPromoted && updatedPromoAmount > 0,
                          'promoReward': (canUsePromo && isPromoted) ? updatedPromoAmount : 0,
                        };
                        
                        if (newSelectedImage != null) updatedData['imagePath'] = finalImageUrl;

                        final firestore = FirebaseFirestore.instance;
                        final market = firestore.collection('market_offers');
                        final inventory = firestore.collection('tools_inventory');
                        final myShopPhone = (tool['phoneNumber'] ?? controller.shopPhone).toString().trim();
                        final syncGroupId = (tool['syncGroupId'] ?? '').toString().trim();
                        final linkedQuery = market
                            .where('phoneNumber', isEqualTo: myShopPhone)
                            .where('syncGroupId', isEqualTo: syncGroupId);
                        final previousAttributes = {
                          'brand': tool['brand'],
                          'model': tool['model'],
                          if (isPhone) ...{
                            'ram': tool['ram'],
                            'internalStorage': initialInternalStorage,
                          } else
                            'capacity': tool['capacity'],
                        };
                        final changedAttributes = <String, dynamic>{
                          for (final key in previousAttributes.keys)
                            if (searchFields[key] != (previousAttributes[key] ?? '').toString().trim())
                              key: searchFields[key],
                        };
                        final linkedOffers = syncGroupId.isNotEmpty && changedAttributes.isNotEmpty
                            ? await linkedQuery.get()
                            : null;

                        final batch = firestore.batch();
                        final merge = SetOptions(merge: true);
                        batch.set(market.doc(docId), updatedData, merge);
                        batch.set(inventory.doc(docId), updatedData, merge);
                        for (final sibling in linkedOffers?.docs ?? []) {
                          if (sibling.id == docId) continue;
                          final data = {...sibling.data(), ...changedAttributes};
                          final siblingSearchFields = offerSearchFields(
                            name: (data['toolName'] ?? data['partName'] ?? currentName).toString(),
                            brand: (data['brand'] ?? '').toString(),
                            model: (data['model'] ?? '').toString(),
                            capacity: (data['capacity'] ?? '').toString(),
                            details: (data['details'] ?? '').toString(),
                            ram: isPhone ? (data['ram'] ?? '').toString() : null,
                            internalStorage: isPhone
                                ? (data['internalStorage'] ?? data['capacity'] ?? '').toString()
                                : null,
                          );
                          batch.set(sibling.reference, siblingSearchFields, merge);
                          batch.set(inventory.doc(sibling.id), siblingSearchFields, merge);
                        }
                        await batch.commit();

                        // 🌟 مزامنة الكمية مع المنشور التوأم (النقدي/الأقساط) لنفس الجهاز في نفس المحل 🌟
                        try {
                          final siblingSnap = syncGroupId.isNotEmpty
                            ? (linkedOffers ?? await linkedQuery.get())
                            : await market
                                .where('phoneNumber', isEqualTo: myShopPhone)
                                .where('toolName', isEqualTo: currentName)
                                .get();

                          for (var sDoc in siblingSnap.docs) {
                            if (sDoc.id == docId) continue;
                            await FirebaseFirestore.instance.collection('market_offers').doc(sDoc.id).set({'quantity': quantityAsInt}, SetOptions(merge: true));
                            await FirebaseFirestore.instance.collection('tools_inventory').doc(sDoc.id).set({'quantity': quantityAsInt}, SetOptions(merge: true));
                            if (quantityAsInt <= 0) {
                              await FirebaseFirestore.instance.collection('spare_parts_new').doc(sDoc.id).delete();
                            } else {
                              final sData = sDoc.data();
                              await FirebaseFirestore.instance.collection('spare_parts_new').doc(sDoc.id).set({
                                'model_name': sData['phoneName'] ?? targetCategoryName,
                                'part_type': sData['toolName'] ?? currentName,
                                'price': int.tryParse((sData['price'] ?? '0').toString().replaceAll(',', '')) ?? 0,
                                'governorate': sData['governorate'] ?? (controller.shopData['governorate'] ?? 'النجف'),
                                'supplier': sData['shopName'] ?? '',
                                'imagePath': sData['imagePath'] ?? finalImageUrl,
                                'isAccessory': sData['isAccessory'] == true,
                                'isInstallment': sData['isInstallment'] == true,
                              }, SetOptions(merge: true));
                            }
                          }
                        } catch (_) {}
                        
                        if (quantityAsInt <= 0) {
                          await FirebaseFirestore.instance.collection('spare_parts_new').doc(docId).delete();
                          
                          String shopPhoneForCompany = controller.shopPhone; 
                          await FirebaseFirestore.instance.collection('company_notifications').add({
                            'title': '⚠️ نفاد أداة',
                            'body': 'الجهاز  (${toolNameCtrl.text.trim()}) أصبح عدده صفر.',
                            'shopPhone': shopPhoneForCompany,
                            'partName': toolNameCtrl.text.trim(),
                            'tabIndex': 1, 
                            'targetId': docId, 
                            'type': 'stock_empty',
                            'createdAt': FieldValue.serverTimestamp(),
                          });

                          if (context.mounted) {
                            Navigator.pop(ctx);
                            Get.snackbar('تنبيه', 'العدد في الجهاز  (${toolNameCtrl.text.trim()}) أصبح صفراً.', snackPosition: SnackPosition.TOP, backgroundColor: Colors.red.withOpacity(0.9), colorText: Colors.white, duration: const Duration(seconds: 5), margin: const EdgeInsets.only(top: 15, left: 10, right: 10), icon: const Icon(Icons.warning_rounded, color: Colors.white));
                          }
                        } else {
                          await FirebaseFirestore.instance.collection('spare_parts_new').doc(docId).set({
                            'model_name': targetCategoryName, 
                            'part_type': toolNameCtrl.text.trim(), 
                            'price': int.tryParse(priceCtrl.text.replaceAll(',', '').trim()) ?? 0,
                            'quality': qualityCtrl.text.trim(),
                            'imagePath': finalImageUrl,
                            'isAccessory': category == 'اكسسوارات', 
                            'isInstallment': isInstallment,
                            'installmentPrice': isInstallment ? installmentPriceCtrl.text.replaceAll(',', '').trim() : "0",
                            'monthlyInstallment': isInstallment ? monthlyInstallmentCtrl.text.replaceAll(',', '').trim() : "0",
                            'monthsCount': monthsCount,
                            'isPromoted': canUsePromo && isPromoted && updatedPromoAmount > 0,
                            'promoReward': (canUsePromo && isPromoted) ? updatedPromoAmount : 0,
                          }, SetOptions(merge: true)); 

                          try {
                            var notifs = await FirebaseFirestore.instance.collection('company_notifications').where('targetId', isEqualTo: docId).get();
                            for (var doc in notifs.docs) { await doc.reference.delete(); }
                          } catch (e) {}

                          if (context.mounted) {
                            Navigator.pop(ctx); 
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("تم حفظ التعديلات بنجاح!"), backgroundColor: Colors.green));
                          }
                        }
                      } catch (e) {
                        if (context.mounted) {
                          setState(() => isPublishing = false); 
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("فشل التعديل: $e"), backgroundColor: Colors.red));
                        }
                      }
                    },
                    child: isPublishing 
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                        : const Text("حفظ التعديلات", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
