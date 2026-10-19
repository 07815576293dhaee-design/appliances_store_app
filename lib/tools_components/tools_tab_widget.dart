import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:get/get.dart'; 
import 'package:flutter/rendering.dart'; 
import 'package:shared_preferences/shared_preferences.dart';
import '../../controller/orders_controller.dart';
import '../../controller/delivery_controller.dart';
import 'tool_card_item.dart';
import 'add_tool_dialog.dart';
import 'edit_tool_dialog.dart';

class ToolsTabWidget extends StatefulWidget {
  final String? category;
  const ToolsTabWidget({super.key, this.category});

  @override
  State<ToolsTabWidget> createState() => _ToolsTabWidgetState();
}

class _ToolsTabWidgetState extends State<ToolsTabWidget> {
  final ScrollController _scrollController = ScrollController();
  final OrdersController controller = Get.find<OrdersController>();
  final DeliveryController deliveryCtrl = Get.put(DeliveryController());
  final RxBool _isButtonVisible = true.obs; 

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.userScrollDirection == ScrollDirection.reverse) {
        if (_isButtonVisible.value) _isButtonVisible.value = false; 
      } else if (_scrollController.position.userScrollDirection == ScrollDirection.forward) {
        if (!_isButtonVisible.value) _isButtonVisible.value = true; 
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _showFullScreenImage(BuildContext context, String imageUrl) {
    if (imageUrl.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              panEnabled: true, minScale: 1, maxScale: 4,
              child: CachedNetworkImage(
                imageUrl: imageUrl, fit: BoxFit.contain,
                placeholder: (context, url) => const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2)),
                errorWidget: (context, url, error) => const Icon(Icons.broken_image, color: Colors.grey),
              ),
            ),
            Positioned(
              top: 10, right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(ctx))
              )
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(String docId, String categoryName) {
    showDialog(
      context: context,
      builder: (dCtx) => Directionality(
        textDirection: TextDirection.rtl, 
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)), 
          title: const Row(children: [Icon(Icons.warning_amber_rounded, color: Colors.red), SizedBox(width: 8), Text("تأكيد الحذف", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold))]), 
          content: Text(categoryName == 'اكسسوارات' ? "هل أنت متأكد من حذف هذا الاكسسوار نهائياً؟" : "هل أنت متأكد من حذف هذا الجهاز نهائياً؟"),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text("إلغاء", style: TextStyle(color: Colors.grey))), 
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red), 
              onPressed: () async { 
                try {
                  var notifs = await FirebaseFirestore.instance.collection('company_notifications').where('targetId', isEqualTo: docId).get();
                  for (var doc in notifs.docs) { await doc.reference.delete(); }
                } catch (e) {}

                await FirebaseFirestore.instance.collection('spare_parts_new').doc(docId).delete();
                await FirebaseFirestore.instance.collection('market_offers').doc(docId).delete();
                await FirebaseFirestore.instance.collection('tools_inventory').doc(docId).delete();
                await FirebaseFirestore.instance.collection('market_tools').doc(docId).delete();
                
                if (context.mounted) {
                  Navigator.pop(dCtx);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(categoryName == 'اكسسوارات' ? "تم حذف الاكسسوار من جميع التطبيقات بنجاح!" : "تم حذف الجهاز من جميع التطبيقات بنجاح!"), backgroundColor: Colors.red));                                                
                }
              },
              child: const Text("نعم، احذف", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))
            )
          ]
        )
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    final String myPhone = controller.shopPhone;
    String merchantType = controller.shopData['merchantType'] ?? 'جملة هواتف';
    String targetCategoryName = merchantType.contains('كهربائيات') ? 'كهربائيات' : 'الأجهزة ';    
    bool isAccessoryTab = widget.category == 'اكسسوارات';

    return Stack( 
      children: [
        Directionality(
          textDirection: TextDirection.rtl,
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('market_offers')
                .where('phoneNumber', isEqualTo: myPhone)
                .where('phoneName', isEqualTo: targetCategoryName)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Color(0xFF0083B0)));
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(widget.category == 'اكسسوارات' ? Icons.headphones : Icons.phone_android_outlined, size: 80, color: Colors.grey), 
                      const SizedBox(height: 15),
                      Text(widget.category == 'اكسسوارات' ? "لا توجد اكسسوارات مضافة حالياً" : "لا توجد أجهزة مضافة حالياً", style: const TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold)), 
                    ],
                  ),
                );
              }

         var allTools = snapshot.data!.docs.toList(); // 🌟 1. نحتفظ بنسخة من كل البيانات قبل الفلترة
              var tools = List.from(allTools);
              
              tools = tools.where((doc) {
                var data = doc.data() as Map<String, dynamic>;
                bool itemIsAccessory = data['isAccessory'] ?? false;
                return isAccessoryTab ? itemIsAccessory : !itemIsAccessory;
              }).toList();

              tools.sort((a, b) {
                var dataA = a.data() as Map<String, dynamic>;
                var dataB = b.data() as Map<String, dynamic>;
                Timestamp? timeA = dataA['createdAt'] ?? dataA['publishedAt'] as Timestamp?;
                Timestamp? timeB = dataB['createdAt'] ?? dataB['publishedAt'] as Timestamp?;
                if (timeA == null && timeB == null) return 0;
                if (timeA == null) return 1;
                if (timeB == null) return -1;
                return timeB.compareTo(timeA);
              });

            WidgetsBinding.instance.addPostFrameCallback((_) {
                // 1. استقبال الـ ID من أي قسم كان (أجهزة أو إكسسوارات)
                String? targetIdToOpen = controller.targetAutoOpenPartId ?? controller.targetAutoOpenToolId;

                if (targetIdToOpen != null) {
                  // 2. البحث عن القطعة داخل قائمة allTools
                  var targetTool = allTools.firstWhereOrNull((t) => t.id == targetIdToOpen);
                  
                  if (targetTool != null) {
                    var toolData = targetTool.data() as Map<String, dynamic>;
                    
                    // تصفير كلا المتغيرين لضمان عدم تكرار الفتح التلقائي عند التمرير
                    controller.targetAutoOpenToolId = null; 
                    controller.targetAutoOpenPartId = null; 
                    
                    // 3. تحديد نوع القسم برمجياً لعنوان النافذة بشكل دقيق
                    String correctCategory = (toolData['isAccessory'] == true) ? 'اكسسوارات' : 'أجهزة';

                    Future.delayed(const Duration(milliseconds: 600), () {
                      if (context.mounted) {
                        showEditToolDialog(context, toolData, targetTool.id, correctCategory, controller, deliveryCtrl);
                      }
                    });
                  }
                }
              });
              return ListView.builder(
                controller: _scrollController, 
                padding: const EdgeInsets.fromLTRB(16, 70, 16, 20),
                itemCount: tools.length,
                itemBuilder: (context, index) {
                  var tool = tools[index].data() as Map<String, dynamic>;
                  String docId = tools[index].id;
                  
                  return ToolCardItem(
                    tool: tool,
                    docId: docId,
                    category: widget.category,
                    onEdit: () => showEditToolDialog(context, tool, docId, widget.category, controller, deliveryCtrl),
                    onDelete: () => _confirmDelete(docId, widget.category ?? ''),
                    onImageTap: (imgUrl) => _showFullScreenImage(context, imgUrl),
                  );
                },
              );
            },
          ),
        ),
        
        Obx(() => AnimatedPositioned(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutBack, 
          top: _isButtonVisible.value ? 15 : -60, 
          left: 0, right: 0,
          child: Center(
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(30),
              child: InkWell(
                onTap: () => showAddToolDialog(context, widget.category, controller, deliveryCtrl), 
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFF0083B0), borderRadius: BorderRadius.circular(30)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.category == 'اكسسوارات' ? "إضافة اكسسوار" : "إضافة جهاز", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))
                    ],
                  ),
                ),
              ),
            ),
          ),
        )),
      ],
    );
  }
}