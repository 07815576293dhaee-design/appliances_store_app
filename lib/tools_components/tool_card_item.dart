import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

class ToolCardItem extends StatelessWidget {
  final Map<String, dynamic> tool;
  final String docId;
  final String? category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Function(String) onImageTap;

  const ToolCardItem({
    super.key,
    required this.tool,
    required this.docId,
    required this.category,
    required this.onEdit,
    required this.onDelete,
    required this.onImageTap,
  });

  Widget _buildSafeImage(String imageUrl, {BoxFit fit = BoxFit.cover}) {
    if (imageUrl.isEmpty) return const Icon(Icons.broken_image, color: Colors.grey);
    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: fit,
      placeholder: (context, url) => const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2)),
      errorWidget: (context, url, error) => const Icon(Icons.broken_image, color: Colors.grey),
    );
  }

  Widget _buildStatField(String label, String value, MaterialColor color, bool isOutOfStock) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Color(0xFF2C3E50), fontWeight: FontWeight.bold, fontSize: 13),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          floatingLabelAlignment: FloatingLabelAlignment.start,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8), 
            borderSide: BorderSide(color: Colors.grey.shade300)
          ),
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          decoration: BoxDecoration(
            color: isOutOfStock ? Colors.grey.shade200 : color.shade50, 
            borderRadius: BorderRadius.circular(6)
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              value, 
              style: TextStyle(
                color: isOutOfStock ? Colors.grey.shade600 : color.shade800, 
                fontWeight: FontWeight.bold, 
                fontSize: 13
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String tName = tool['toolName'] ?? tool['partName'] ?? 'بدون اسم';
    String qtyStr = tool['quantity']?.toString() ?? '0';
    int qtyInt = int.tryParse(qtyStr) ?? 0;
    bool isOutOfStock = qtyInt <= 0;
    
    String priceString = tool['price']?.toString() ?? '0';
    String formattedPrice = priceString.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},'); 
    
    String imagePath = tool['imagePath'] ?? '';
    String details = tool['details'] ?? '';

    bool isInstallment = tool['isInstallment'] ?? false;
    String instPriceStr = tool['installmentPrice']?.toString() ?? '0';
    String formattedInstPrice = instPriceStr.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},');
    String monthlyInstStr = tool['monthlyInstallment']?.toString() ?? '0';
    String formattedMonthlyInst = monthlyInstStr.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},');
    double instPriceNum = double.tryParse(instPriceStr.replaceAll(',', '')) ?? 0;
    double monthlyInstNum = double.tryParse(monthlyInstStr.replaceAll(',', '')) ?? 0;
    String monthsCount = monthlyInstNum > 0 ? (instPriceNum / monthlyInstNum).ceil().toString() : "0";

    // 🌟 فحص هل توجد مكافأة ترويج مفعلة 🌟
    int promoRewardVal = int.tryParse(tool['promoReward']?.toString().replaceAll(',', '') ?? '0') ?? 0;
    bool hasPromo = (tool['isPromoted'] == true) && (promoRewardVal > 0);
    String formattedPromo = promoRewardVal.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );

    // 🌟 حساب ارتفاع الصورة بدقة ليطابق نهاية الحقول تماماً 🌟
    final bool hasDetails = details.trim().isNotEmpty;
    
    // 🌟 تم زيادة الارتفاع هنا (380 بدلاً من 326) و (315 بدلاً من 270) لإنهاء مشكلة الخط الأصفر والأسود 🌟
    final double targetHeight = isInstallment
        ? (hasPromo ? 380.0 : 315.0)
        : (hasDetails ? 250.0 : (hasPromo ? 170.0 : 115.0));
    return Opacity(
      opacity: isOutOfStock ? 0.75 : 1.0,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8.0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: isOutOfStock ? Colors.grey.shade400 : Colors.grey.shade200, width: 1.5),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Divider(color: Colors.grey.shade400, thickness: 1)),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  decoration: BoxDecoration(color: Colors.blueGrey.shade50, borderRadius: BorderRadius.circular(20)),
                  child: Text(tName, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2C3E50), fontSize: 16)),
                ),
                Expanded(child: Divider(color: Colors.grey.shade400, thickness: 1)),
              ],
            ),
            const SizedBox(height: 15),

            // 🌟 القسم الأوسط: الحقول يميناً والصورة يساراً بارتفاع متطابق 100% 🌟
            SizedBox(
              height: targetHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 1,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildStatField("سعر النقد", "$formattedPrice د.ع", Colors.green, isOutOfStock),
                        _buildStatField("عدد القطع المتوفر", isOutOfStock ? "نفدت" : qtyStr, Colors.orange, isOutOfStock),
                        if (isInstallment) ...[
                          _buildStatField("سعر القطعة بالأقساط", "$formattedInstPrice د.ع", Colors.blue, isOutOfStock),
                          _buildStatField("القسط الشهري", "$formattedMonthlyInst د.ع", Colors.teal, isOutOfStock),
                          _buildStatField("عدد الأشهر", "$monthsCount شهر", Colors.purple, isOutOfStock),
                        ],
                        if (hasPromo)
                          _buildStatField("مكافأة الترويج 📢", "$formattedPromo د.ع", Colors.amber, isOutOfStock),

                        // 🌟 إذا كان بدون أقساط: يوضع التعليق تحت الحقول مباشرة ويمتد إلى نهاية الصورة 🌟
                        if (!isInstallment && hasDetails)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: "تفاصيل أخرى",
                                  labelStyle: const TextStyle(color: Color(0xFF2C3E50), fontWeight: FontWeight.bold, fontSize: 13),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  floatingLabelAlignment: FloatingLabelAlignment.start,
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: BorderSide(color: Colors.grey.shade300),
                                  ),
                                ),
                                child: Container(
                                  width: double.infinity,
                                  height: double.infinity,
                                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                                  alignment: Alignment.topRight,
                                  child: Scrollbar(
                                    thumbVisibility: true,
                                    child: SingleChildScrollView(
                                      physics: const BouncingScrollPhysics(),
                                      child: Text(
                                        details,
                                        textAlign: TextAlign.right,
                                        textDirection: TextDirection.rtl,
                                        style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 12.5, height: 1.4),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 1,
                    child: Padding(
                      // إزالة الـ 8 بكسل السفلية لتنتهي الصورة على نفس خط آخر حقل بالضبط
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: GestureDetector(
                        onTap: () => onImageTap(imagePath),
                        child: Container(
                          height: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.blueGrey.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.blueGrey.shade200, width: 1.5),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              imagePath.isNotEmpty
                                  ? ClipRRect(borderRadius: BorderRadius.circular(8), child: _buildSafeImage(imagePath, fit: BoxFit.cover))
                                  : const Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.phone_android, color: Colors.blueGrey, size: 50),
                                        SizedBox(height: 10),
                                        Text("لا توجد صورة", style: TextStyle(color: Colors.blueGrey, fontSize: 12, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                              if (isOutOfStock)
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.red.withOpacity(0.9),
                                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: const Text(
                                      "نفدت الكمية",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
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

            const SizedBox(height: 6),

            // 🌟 في حالة الأقساط فقط: يظهر التعليق أسفل الصورة والحقول بعرض الكارت 🌟
            if (isInstallment && hasDetails)
              Padding(
                padding: const EdgeInsets.only(bottom: 10.0),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: "تفاصيل أخرى",
                    labelStyle: const TextStyle(color: Color(0xFF2C3E50), fontWeight: FontWeight.bold, fontSize: 13),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    floatingLabelAlignment: FloatingLabelAlignment.start,
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                    alignment: Alignment.topRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 65),
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Text(
                            details,
                            textAlign: TextAlign.right,
                            textDirection: TextDirection.rtl,
                            style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 13, height: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
             
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4C75A3), padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), elevation: 0),
                    onPressed: onEdit, 
                    child: const FittedBox(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.edit, color: Colors.white, size: 16), SizedBox(width: 4), Text("تعديل", style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))])),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC95B5B), padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), elevation: 0),
                    onPressed: onDelete,
                    child: const FittedBox(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.delete, color: Colors.white, size: 16), SizedBox(width: 4), Text("حذف", style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))])),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}