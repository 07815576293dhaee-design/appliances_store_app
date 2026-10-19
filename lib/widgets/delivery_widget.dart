import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controller/delivery_controller.dart'; 
import '../controller/orders_controller.dart'; // 🌟 تأكد من إضافة هذا الاستيراد لجلب بيانات المحل

class DeliveryWidgets {
  static final DeliveryController controller = Get.put(DeliveryController());

 // ==========================================
  // 1. زر التفعيل (الشريط العلوي)
  // ==========================================
  static Widget buildDeliverySwitch() {
    return Obx(() {
      // جلب OrdersController لقراءة الحالة وتحديثها بناءً على الكود الجديد للشركة
      final ordersCtrl = Get.find<OrdersController>();
      
      return Transform.scale(
        scale: 0.8,
        child: Switch(
          value: ordersCtrl.isDeliveryAvailable.value,
          activeColor: Colors.green,
          inactiveThumbColor: Colors.grey.shade300,
          inactiveTrackColor: Colors.grey.shade400,
          onChanged: (val) {
            ordersCtrl.toggleDelivery(val); // استدعاء الدالة السريعة من OrdersController
          },
        ),
      );
    });
  }

  // ==========================================
  // 2. خريطة العراق الشاملة (للتوصيل الديناميكي)
  // ==========================================
  static const Map<String, Map<String, List<String>>> iraqLocations = {
    'الأنبار': {
      'قضاء الرمادي': ['مركز قضاء الرمادي', 'ناحية الوفاء'],
      'قضاء هيت': ['مركز قضاء هيت', 'ناحية البغدادي', 'ناحية كبيسة', 'ناحية الفرات'],
      'قضاء الفلوجة': ['مركز قضاء الفلوجة', 'ناحية الصقلاوية', 'ناحية الكرمة'],
      'قضاء عنه': ['مركز قضاء عنه'],
      'قضاء حديثة': ['مركز قضاء حديثة', 'ناحية الحقلانية', 'ناحية بروانة'],
      'قضاء الرطبة': ['مركز قضاء الرطبة', 'ناحية الوليد', 'ناحية النخيب'],
      'قضاء القائم': ['مركز قضاء القائم', 'ناحية العبور', 'ناحية العبيدي'],
      'قضاء راوة': ['مركز قضاء راوة'],
      'قضاء العامرية': ['مركز قضاء العامرية'],
      'قضاء الحبانية': ['مركز قضاء الحبانية'],
    },
    'بابل': {
      'قضاء الحلة': ['مركز قضاء الحلة', 'ناحية الكفل', 'ناحية أبي غرق'],
      'قضاء المحاويل': ['مركز قضاء المحاويل', 'ناحية المشروع', 'ناحية الإمام', 'ناحية النيل'],
      'قضاء الهاشمية': ['مركز قضاء الهاشمية', 'ناحية القاسم', 'ناحية الطليعة'],
      'قضاء الحمزة الغربي': ['مركز قضاء الحمزة الغربي', 'ناحية المدحتية', 'ناحية الشوملي', 'ناحية الخميسية', 'ناحية الحصين'],
      'قضاء المسيب': ['مركز قضاء المسيب', 'ناحية سدة الهندية', 'ناحية جرف النصر', 'ناحية الإسكندرية'],
    },
    'بغداد': {
      'قضاء الرصافة': ['مركز قضاء الرصافة', 'ناحية الكرادة الشرقية', 'ناحية بغداد الجديدة', 'ناحية فلسطين'],
      'قضاء الأعظمية': ['مركز قضاء الأعظمية', 'ناحية الزهور', 'ناحية الراشدية', 'ناحية الفحامة'],
      'قضاء الصدر الأولى': ['مركز قضاء الصدر الأولى', 'ناحية الصديق الأكبر', 'ناحية الفرات'],
      'قضاء الصدر الثانية': ['مركز قضاء الصدر الثانية', 'ناحية أبناء الرافدين', 'ناحية المنورة'],
      'قضاء الكرخ': ['مركز قضاء الكرخ', 'ناحية المنصور', 'ناحية المأمون'],
      'قضاء الكاظمية': ['مركز قضاء الكاظمية', 'ناحية ذات السلاسل', 'ناحية التاجي'],
      'قضاء المحمودية': ['مركز قضاء المحمودية', 'ناحية اللطيفية', 'ناحية الرشيد', 'ناحية اليوسفية'],
      'قضاء أبي غريب': ['مركز قضاء أبي غريب', 'ناحية النصر والسلام', 'ناحية بوابة السلام'],
      'قضاء الطارمية': ['مركز قضاء الطارمية', 'ناحية المشاهدة', 'ناحية العبايجي'],
      'قضاء المدائن': ['مركز قضاء المدائن', 'ناحية الجسر', 'ناحية الوحدة'],
    },
    'البصرة': {
      'قضاء البصرة': ['مركز قضاء البصرة', 'ناحية الهارثة'],
      'قضاء أبي الخصيب': ['مركز قضاء أبي الخصيب', 'ناحية السيبة'],
      'قضاء الزبير': ['مركز قضاء الزبير', 'ناحية سفوان', 'ناحية أم قصر'],
      'قضاء القرنة': ['مركز قضاء القرنة', 'ناحية الدير', 'ناحية الثغر'],
      'قضاء الفاو': ['مركز قضاء الفاو'],
      'قضاء شط العرب': ['مركز قضاء شط العرب', 'ناحية النشوة'],
      'قضاء المدينة': ['مركز قضاء المدينة', 'ناحية عز الدين سليم', 'ناحية الإمام الصادق'],
    },
    'دهوك': {
      'قضاء دهوك': ['مركز قضاء دهوك', 'ناحية زاويتة', 'ناحية مانكيشك'],
      'قضاء سميل': ['مركز قضاء سميل', 'ناحية باتيل'],
      'قضاء زاخو': ['مركز قضاء زاخو', 'ناحية دركار', 'ناحية باتيفا'],
      'قضاء العمادية': ['مركز قضاء العمادية', 'ناحية سرسنك', 'ناحية كاني ماسي', 'ناحية ديرلوك', 'ناحية جامانكي', 'ناحية بامرني'],
      'قضاء الشيخان': ['مركز قضاء الشيخان', 'ناحية قصروك', 'ناحية أتريش', 'ناحية باعدري', 'ناحية آكري', 'ناحية دينارته', 'ناحية بجيل', 'ناحية كردسين'],
      'قضاء بردرش': ['مركز قضاء بردرش', 'ناحية دارتو', 'ناحية روفيا', 'ناحية كلك'],
    },
    'ديالى': {
      'قضاء بعقوبة': ['مركز قضاء بعقوبة', 'ناحية خرنبات', 'ناحية الهويدر', 'ناحية بني سعد', 'ناحية بهرز', 'ناحية العبارة'],
      'قضاء المقدادية': ['مركز قضاء المقدادية', 'ناحية أبي صيدا', 'ناحية الوجيهية'],
      'قضاء الخالص': ['مركز قضاء الخالص', 'ناحية المنصورية', 'ناحية هبهب', 'ناحية جديدة الشط', 'ناحية المحمودية (الأسود)', 'ناحية سد العظيم', 'ناحية السلام (ديالى)', 'ناحية الغالبية'],
      'قضاء خانقين': ['مركز قضاء خانقين', 'ناحية الوند', 'ناحية جلولاء', 'ناحية السعدية'],
      'قضاء بلدروز': ['مركز قضاء بلدروز', 'ناحية كنعان', 'ناحية مندلي', 'ناحية قزانية'],
      'قضاء كفري': ['مركز قضاء كفري', 'ناحية قرة تبة', 'ناحية جبارة'],
    },
    'أربيل': {
      'قضاء أربيل': ['مركز قضاء أربيل', 'ناحية بحركة', 'ناحية عنكاوة', 'ناحية شمامك'],
      'قضاء سهل أربيل': ['مركز قضاء سهل أربيل', 'ناحية دارتو', 'ناحية قوشتبة', 'ناحية رزكاري', 'ناحية كسنزان'],
      'قضاء سوران': ['مركز قضاء سوران', 'ناحية خليفان', 'ناحية ديانا', 'ناحية سيدكان'],
      'قضاء شقلاوة': ['مركز قضاء شقلاوة', 'ناحية صلاح الدين', 'ناحية حرير', 'ناحية هيران', 'ناحية باسرمة', 'ناحية باليسان'],
      'قضاء جومان': ['مركز قضاء جومان', 'ناحية حاج عمران', 'ناحية سميلان', 'ناحية كلالة', 'ناحية قسري'],
      'قضاء كويسنجق': ['مركز قضاء كويسنجق', 'ناحية طق طق', 'ناحية شورش', 'ناحية آشتي', 'ناحية سكتان', 'ناحية سيكردكان'],
      'قضاء ميركسور': ['مركز قضاء ميركسور', 'ناحية بارزان', 'ناحية بيران', 'ناحية شيروان مزن', 'ناحية مزني', 'ناحية كورتو'],
      'قضاء خبات': ['مركز قضاء خبات', 'ناحية دارشكران', 'ناحية رزكاري', 'ناحية كوركوسك'],
      'قضاء راوندوز': ['مركز قضاء راوندوز', 'ناحية ورتي'],
    },
    'كربلاء': {
      'قضاء كربلاء': ['مركز قضاء كربلاء', 'ناحية الحسينية', 'ناحية الحر'],
      'قضاء عين التمر': ['مركز قضاء عين التمر'],
      'قضاء الهندية': ['مركز قضاء الهندية', 'ناحية الجدول الغربي', 'ناحية الخيرات'],
    },
    'كركوك': {
      'قضاء كركوك': ['مركز قضاء كركوك', 'ناحية بايجي', 'ناحية ألتون كوبري', 'ناحية الملتقى (ملا عبد الله)', 'ناحية تازة خورماتو', 'ناحية ليلان', 'ناحية شوان', 'ناحية قرة هنجير (الربيع)'],
      'قضاء الحويجة': ['مركز قضاء الحويجة', 'ناحية العباسي', 'ناحية الرياض', 'ناحية الزاب'],
      'قضاء داقوق': ['مركز قضاء داقوق', 'ناحية الرشاد'],
      'قضاء دبس': ['مركز قضاء دبس', 'ناحية سركران'],
    },
    'ميسان': {
      'قضاء العمارة': ['مركز قضاء العمارة', 'ناحية كميت'],
      'قضاء علي الغربي': ['مركز قضاء علي الغربي', 'ناحية علي الشرقي'],
      'قضاء الميمونة': ['مركز قضاء الميمونة', 'ناحية السلام', 'ناحية السيد أحمد الرفاعي'],
      'قضاء قلعة صالح': ['مركز قضاء قلعة صالح', 'ناحية العزير'],
      'قضاء المجر الكبير': ['مركز قضاء المجر الكبير', 'ناحية العدل', 'ناحية الخير'],
      'قضاء الكحلاء': ['مركز قضاء الكحلاء', 'ناحية المشرح', 'ناحية بني هاشم'],
    },
    'المثنى': {
      'قضاء السماوة': ['مركز قضاء السماوة', 'ناحية السوير'],
      'قضاء الرميثة': ['مركز قضاء الرميثة', 'ناحية المجد', 'ناحية النجمي', 'ناحية الهلال'],
      'قضاء السلمان': ['مركز قضاء السلمان', 'ناحية البصية'],
      'قضاء الخضر': ['مركز قضاء الخضر', 'ناحية الدراجي'],
      'قضاء الوركاء': ['مركز قضاء الوركاء', 'ناحية الكرامة'],
    },
    'النجف': {
      'قضاء النجف': ['مركز قضاء النجف', 'ناحية الحيدرية', 'ناحية الشبكة'],
      'قضاء الكوفة': ['مركز قضاء الكوفة', 'ناحية العباسية', 'ناحية الحرية'],
      'قضاء المناذرة': ['مركز قضاء المناذرة', 'ناحية الحيرة'],
      'قضاء المشخاب': ['مركز قضاء المشخاب', 'ناحية القادسية'],
    },
    'نينوى': {
      'قضاء الموصل': ['مركز قضاء الموصل', 'ناحية بعشيقة', 'ناحية الشورة', 'ناحية حمام العليل', 'ناحية القيارة', 'ناحية المحلبية', 'ناحية الحميدات'],
      'قضاء الحمدانية': ['مركز قضاء الحمدانية', 'ناحية النمرود', 'ناحية برطلة'],
      'قضاء تلكيف': ['مركز قضاء تلكيف', 'ناحية وانة', 'ناحية ألقوش'],
      'قضاء سنجار': ['مركز قضاء سنجار', 'ناحية الشمال', 'ناحية القيروان'],
      'قضاء تلعفر': ['مركز قضاء تلعفر', 'ناحية زمار', 'ناحية ربيعة', 'ناحية العياضية'],
      'قضاء الشيخان': ['مركز قضاء الشيخان', 'ناحية زيلكان'],
      'قضاء الحضر': ['مركز قضاء الحضر', 'ناحية تل عبطة'],
      'قضاء البعاج': ['مركز قضاء البعاج', 'ناحية القحطانية'],
      'قضاء مخمور': ['مركز قضاء مخمور', 'ناحية الكوير', 'ناحية كنديناوة', 'ناحية قراج', 'ناحية ملا قرة'],
      'قضاء سميل': ['مركز قضاء سميل', 'ناحية فايدة'],
    },
    'القادسية (الديوانية)': {
      'قضاء الديوانية': ['مركز قضاء الديوانية', 'ناحية السنية', 'ناحية الشافعية', 'ناحية الدغارة'],
      'قضاء عفك': ['مركز قضاء عفك', 'ناحية نفر', 'ناحية البدير', 'ناحية سومر'],
      'قضاء الشامية': ['مركز قضاء الشامية', 'ناحية غماس', 'ناحية المهناوية', 'ناحية الصلاحية'],
      'قضاء الحمزة': ['مركز قضاء الحمزة', 'ناحية السدير', 'ناحية الشنافية'],
    },
    'صلاح الدين': {
      'قضاء تكريت': ['مركز قضاء تكريت'],
      'قضاء العلم': ['مركز قضاء العلم'],
      'قضاء طوز خورماتو': ['مركز قضاء طوز خورماتو', 'ناحية آمرلي', 'ناحية ينكجة', 'ناحية سليمان بك'],
      'قضاء سامراء': ['مركز قضاء سامراء', 'ناحية المعتصم', 'ناحية دجلة'],
      'قضاء بلد': ['مركز قضاء بلد', 'ناحية الحاتمية', 'ناحية الضلوعية', 'ناحية الإسحاقي', 'ناحية يثرب'],
      'قضاء بيجي': ['مركز قضاء بيجي', 'ناحية الصينية'],
      'قضاء الدور': ['مركز قضاء الدور'],
      'قضاء الشرقاط': ['مركز قضاء الشرقاط', 'ناحية آشور', 'ناحية السهل الاخضر', 'ناحية تلول الباج', 'ناحية مكحول'],
      'قضاء الدجيل': ['مركز قضاء الدجيل', 'ناحية سيد غريب', 'ناحية الشيخ جميل'],
    },
    'السليمانية': {
      'قضاء السليمانية': ['مركز قضاء السليمانية', 'ناحية بكرجو', 'ناحية بازیان', 'ناحية تانجرو'],
      'قضاء قرة داغ': ['مركز قضاء قرة داغ', 'ناحية سيه سيتان'],
      'قضاء شهرزور': ['مركز قضاء شهرزور', 'ناحية حلبجة تازة', 'ناحية وارماوا'],
      'قضاء سيد صادق': ['مركز قضاء سيد صادق', 'ناحية سروجك'],
      'قضاء بنجوين': ['مركز قضاء بنجوين', 'ناحية كرمك', 'ناحية تالباريز'],
      'قضاء شاربازير': ['مركز قضاء شاربازير', 'ناحية جوارتا', 'ناحية سيويل', 'ناحية سيتك', 'ناحية زلان', 'ناحية كابيلون'],
      'قضاء ماوت': ['مركز قضاء ماوت'],
      'قضاء بشدر': ['مركز قضاء بشدر', 'ناحية قلعة دزا', 'ناحية هيرو', 'ناحية هلشو', 'ناحية جاراوة', 'ناحية ناوه دشت', 'ناحية عيسوي'],
      'قضاء رانية': ['مركز قضاء رانية', 'ناحية جوارقورنة', 'ناحية حاجیاوة', 'ناحية بيتواتة', 'ناحية سركبكان'],
      'قضاء دوكان': ['مركز قضاء دوكان', 'ناحية سورداش', 'ناحية بيرة مكرون', 'ناحية خلكان', 'ناحية خدران', 'ناحية بنكرد'],
      'قضاء دربندخان': ['مركز قضاء دربندخان', 'ناحية باو خوشين'],
      'قضاء كلار': ['مركز قضاء كلار', 'ناحية كلار / رزكاري', 'ناحية بيباز', 'ناحية شيخ طويل'],
      'قضاء كفري': ['مركز قضاء كفري', 'ناحية آوة سبي', 'ناحية سرقلعة', 'ناحية نوجول', 'ناحية كوكس'],
      'قضاء جمجمال': ['مركز قضاء جمجمال', 'ناحية شورش', 'ناحية سنكاو', 'ناحية تكية', 'ناحية أغجلر', 'ناحية قادر كرم', 'ناحية تكية جباري'],
      'قضاء خانقين (السليمانية)': ['مركز قضاء خانقين', 'ناحية ميدان', 'ناحية قورة تو'],
    },
    'حلبجة': {
      'قضاء حلبجة': ['مركز قضاء حلبجة', 'ناحية سيروان', 'ناحية خورمال', 'ناحية بيارا', 'ناحية بامو'],
    },
    'ذي قار': {
      'قضاء الناصرية': ['مركز قضاء الناصرية', 'ناحية البطحاء', 'ناحية سيد دخيل', 'ناحية أور'],
      'قضاء الرفاعي': ['مركز قضاء الرفاعي', 'ناحية قلعة سكر', 'ناحية النصر', 'ناحية الفجر'],
      'قضاء سوق الشيوخ': ['مركز قضاء سوق الشيوخ', 'ناحية العكيكة', 'ناحية كرمة بني سعيد', 'ناحية الفضلية', 'ناحية الطار'],
      'قضاء الجبايش': ['مركز قضاء الجبايش', 'ناحية الحمار'],
      'قضاء الفهود': ['مركز قضاء الفهود', 'ناحية العمايرة'],
      'قضاء الشطرة': ['مركز قضاء الشطرة', 'ناحية الدواية', 'ناحية الغراف'],
      'قضاء الإصلاح': ['مركز قضاء الإصلاح'],
    },
    'واسط': {
      'قضاء الكوت': ['مركز قضاء الكوت', 'ناحية واسط', 'ناحية شيخ سعد', 'ناحية القصبة القديمة (الدجيلي)'],
      'قضاء النعمانية': ['مركز قضاء النعمانية'],
      'قضاء الأحرار': ['مركز قضاء الأحرار'],
      'قضاء الحي': ['مركز قضاء الحي', 'ناحية البشائر'],
      'قضاء الموفقية': ['مركز قضاء الموفقية'],
      'قضاء بدرة': ['مركز قضاء بدرة', 'ناحية جصان', 'ناحية الذهب (زرباطية)'],
      'قضاء الصويرة': ['مركز قضاء الصويرة', 'ناحية الشحيمية'],
      'قضاء الزبيدية': ['مركز قضاء الزبيدية'],
      'قضاء العزيزية': ['مركز قضاء العزيزية', 'ناحية تاج الدين (الحفرية)', 'ناحية الدبوني', 'ناحية سيد الشهداء'],
    },
  };

  // ==========================================
  // 3. الشريط الأخضر الذكي
  // ==========================================
  static Widget buildDeliveryBanner() {
    return Obx(() {
      if (controller.showDistanceCounter.value) {
        return Positioned(
          top: 20,
          child: GestureDetector(
onTap: showRegionAdjustmentDialog,            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(30),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.green.shade600,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.delivery_dining, color: Colors.white),
                    const SizedBox(width: 10),
                    Text(
"مناطق التوصيل: ${controller.regionPrices.length}",                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(width: 15),
                    const Icon(Icons.arrow_drop_down, color: Colors.white70, size: 24),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return const SizedBox.shrink();
    });
  }
// ==========================================
  // 4. نافذة التحكم بمناطق التوصيل (الديناميكية)
  // ==========================================
static void showRegionAdjustmentDialog() {  
    controller.cancelTimerTemp();

    Get.dialog(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.map, color: Colors.green),
              const SizedBox(width: 10),
              const Expanded(child: Text("مناطق التوصيل", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              // 🌟 زر إضافة محافظة جديدة
              IconButton(
                icon: const Icon(Icons.add_circle, color: Colors.orange, size: 28),
                onPressed: () => _showAddGovernorateDialog(),
              )
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 350, 
            child: Column(
              children: [
                const Text("اختر المناطق التي يمكنك التوصيل إليها:", 
                  style: TextStyle(fontSize: 12, color: Colors.black54), textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Expanded(
                  child: Obx(() {
                    String shopGov = Get.find<OrdersController>().shopData['governorate'] ?? 'النجف';
                    // جلب المحافظة الأم + المحافظات الإضافية
                    List<String> activeGovs = [shopGov, ...controller.extraGovernorates];

                    List<Widget> listItems = [];

                    for (String gov in activeGovs) {
                      if (iraqLocations.containsKey(gov)) {
                        // 🌟 إضافة عنوان المحافظة
                        listItems.add(
                          Padding(
                            padding: const EdgeInsets.only(top: 15, bottom: 5, right: 5),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("📍 محافظة $gov", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 16)),
                                // إظهار زر الحذف فقط للمحافظات الإضافية (لا يمكن حذف المحافظة الأم)
                               if (gov != shopGov)
  InkWell(
    onTap: () {
      // 1. استخراج جميع نواحي ومناطق هذه المحافظة لحذف أسعارها
      List<String> regionsToDelete = [];
      iraqLocations[gov]?.values.forEach((subs) {
        regionsToDelete.addAll(subs);
      });

      // 2. إظهار نافذة التأكيد المنبثقة
      Get.dialog(
        Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red),
                SizedBox(width: 8),
                Text("تأكيد الحذف", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: Text(
              "هل أنت متأكد من إزالة محافظة ($gov) بجميع مناطقها وإلغاء أسعار توصيلها؟",
              style: const TextStyle(fontSize: 14),
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(),
                child: const Text("إلغاء", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () {
                  controller.removeGovernorate(gov, regionsToDelete);
                  Get.back(); // إغلاق النافذة بعد الحذف
                },
                child: const Text("حذف", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    },
    child: const Icon(Icons.delete_outline, color: Colors.red, size: 22),
  )
                              ],
                            ),
                          )
                        );

                        iraqLocations[gov]!.forEach((district, subDistricts) {
                          // إضافة اسم القضاء
                          listItems.add(
                            Padding(
                              padding: const EdgeInsets.only(top: 10, bottom: 5, right: 20),
                              child: Text(district, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0083B0), fontSize: 14)),
                            )
                          );

                          // إضافة نواحي ومراكز القضاء (مع التشيك بوكس)
                          for (String sub in subDistricts) {
                            listItems.add(_buildRegionCheckboxRow(sub));
                          }
                        });
                      }
                    }

                    return listItems.isEmpty 
                      ? const Center(child: Text("لا توجد مناطق متاحة"))
                      : ListView(
                          shrinkWrap: true,
                          children: listItems,
                        );
                  }),
                ),
              ],
            ),
          ),
          actions: [
            Obx(() {
              String activeRegion = controller.activeEditRegion.value;
              bool isEditing = activeRegion.isNotEmpty && controller.regionPrices.containsKey(activeRegion);

              return SizedBox(
                width: double.maxFinite,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    isEditing 
                        ? Row(
                            children: [
                              InkWell(
                                onTap: () {
                                  controller.adjustPrice(activeRegion, 500); 
                                  controller.setEditingRegion(activeRegion); 
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.green.shade200)),
                                  child: const Icon(Icons.add, size: 22, color: Colors.green),
                                ),
                              ),
                              const SizedBox(width: 12),
                              InkWell(
                                onTap: () {
                                  controller.adjustPrice(activeRegion, -500); 
                                  controller.setEditingRegion(activeRegion); 
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.red.shade200)),
                                  child: const Icon(Icons.remove, size: 22, color: Colors.red),
                                ),
                              ),
                            ],
                          )
                        : const SizedBox(), 

                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                      onPressed: () {
                        Get.back(); 
                        controller.showBannerTemp(); 
                      },
                      child: const Text("حفظ الإعدادات", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // 🌟 أداة التشيك بوكس المنفصلة لتنظيم الكود
  static Widget _buildRegionCheckboxRow(String regionName) {
    return Obx(() {
      bool isSelected = controller.regionPrices.containsKey(regionName);
      double currentPrice = isSelected ? controller.regionPrices[regionName]! : 0.0;
      bool isEditing = controller.activeEditRegion.value == regionName; 

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: isSelected,
              activeColor: Colors.green,
              onChanged: (bool? value) {
                controller.toggleRegion(regionName);
                if (value == true) {
                  controller.setEditingRegion(regionName);
                }
              },
            ),
            Expanded(
              child: Text(
                regionName, 
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.black87 : Colors.black54,
                  fontSize: 14
                )
              ),
            ),
            if (isSelected)
              GestureDetector(
                onTap: () => controller.setEditingRegion(regionName),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isEditing ? Colors.green.shade50 : Colors.transparent, 
                    borderRadius: BorderRadius.circular(8),
                    border: isEditing ? Border.all(color: Colors.green.shade300) : null,
                  ),
                  child: Text(
                    "${currentPrice.toInt()} د.ع",
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: isEditing ? Colors.green.shade700 : Colors.green),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }

  // 🌟 نافذة إضافة محافظة
  static void _showAddGovernorateDialog() {
    String shopGov = Get.find<OrdersController>().shopData['governorate'] ?? 'النجف';
    
    // فلترة المحافظات: إزالة المحافظة الأم والمحافظات المضافة مسبقاً
    List<String> availableGovs = iraqLocations.keys.where((g) => g != shopGov && !controller.extraGovernorates.contains(g)).toList();

    Get.dialog(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: const Text("إضافة محافظة للتوصيل", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0083B0))),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: availableGovs.isEmpty
                ? const Center(child: Text("تمت إضافة جميع المحافظات مسبقاً"))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: availableGovs.length,
                    itemBuilder: (ctx, idx) {
                      return ListTile(
                        title: Text(availableGovs[idx], style: const TextStyle(fontWeight: FontWeight.bold)),
                        trailing: const Icon(Icons.add_circle_outline, color: Colors.green),
                        onTap: () {
                          controller.addGovernorate(availableGovs[idx]);
                          Get.back(); // إغلاق نافذة الإضافة والعودة للنافذة الرئيسية
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(),
              child: const Text("رجوع", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            )
          ],
        ),
      )
    );
  }
}
