import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../tools_components/product_photo_gallery.dart'
    show productImageUrls, productPhotoLimit;

const _teal = Color(0xff00645b);
typedef PhotoBuilder = Widget Function(String);

Future<Map<String, dynamic>> _load(String id) async {
  if (id.isEmpty || id.contains('/')) return {};
  final offers = FirebaseFirestore.instance.collection('market_offers');
  final data = (await offers.doc(id).get()).data() ?? <String, dynamic>{};
  final group = data['syncGroupId'];
  final phone = data['phoneNumber'];
  var urls = productImageUrls(data);
  if (group != null &&
      group != '' &&
      phone != null &&
      urls.length < productPhotoLimit) {
    try {
      final linked = await offers
          .where('phoneNumber', isEqualTo: phone)
          .where('syncGroupId', isEqualTo: group)
          .get();
      for (final doc in linked.docs) {
        final m = doc.data();
        if (m['isInstallment'] != true ||
            m['governorate'] != data['governorate'] ||
            m['phoneName'] != data['phoneName'] ||
            (m['isAccessory'] == true) != (data['isAccessory'] == true))
          continue;
        final other = productImageUrls(m);
        if (other.length > urls.length) urls = other;
      }
    } on FirebaseException {/* The main offer remains usable offline. */}
  }
  return {...data, 'imageUrls': urls};
}

class CashProduct extends StatefulWidget {
  final Map item;
  final String price;
  final PhotoBuilder photo;
  const CashProduct(
      {super.key,
      required this.item,
      required this.price,
      required this.photo});
  @override
  State<CashProduct> createState() => _CashProductState();
}

class _CashProductState extends State<CashProduct> {
  late final offer = _load((widget.item['offerId'] ?? '').toString());
  int selected = 0;
  Widget field(String label, String value, {bool details = false}) =>
      InputDecorator(
          decoration: InputDecoration(
              labelText: label,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              labelStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(9))),
          child: Center(
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: details
                          ? MediaQuery.textScalerOf(context).scale(13) * 1.4 * 2
                          : double.infinity),
                  child: SingleChildScrollView(
                      primary: false,
                      child: Text(value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: details ? 13 : 15,
                              fontWeight: FontWeight.bold,
                              height: details ? 1.4 : 1.2))))));
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
      future: offer,
      builder: (context, s) {
        final item = Map<String, dynamic>.from(widget.item);
        final data = s.data ?? {};
        final saved = productImageUrls(item);
        final live = productImageUrls(data);
        final urls = item['imageUrls'] is List && saved.isNotEmpty
            ? saved
            : live.isNotEmpty
                ? live
                : saved;
        final details =
            (item['details'] ?? data['details'] ?? '').toString().trim();
        final i = selected % (urls.isEmpty ? 1 : urls.length);
        void open() async {
          final result = await showDialog<int>(
              context: context,
              builder: (_) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: _Viewer(urls, i, widget.photo)));
          if (mounted && result != null) setState(() => selected = result);
        }

        Widget arrow(bool next) => Positioned(
            top: 0,
            bottom: 0,
            left: next ? 0 : null,
            right: next ? null : 0,
            child: Center(
                child: IconButton(
                    tooltip: next ? 'الصورة التالية' : 'الصورة السابقة',
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    alignment:
                        next ? Alignment.centerLeft : Alignment.centerRight,
                    iconSize: 17,
                    icon: Icon(
                        next
                            ? Icons.keyboard_arrow_left
                            : Icons.keyboard_arrow_right,
                        color: const Color(0x99002220),
                        shadows: const [
                          Shadow(color: Colors.white, blurRadius: 3)
                        ]),
                    onPressed: () => setState(() =>
                        selected = (i + (next ? 1 : -1)) % urls.length))));
        return SizedBox(
            height: 210 *
                MediaQuery.textScalerOf(context).scale(16).clamp(16, 32) /
                16,
            child: Row(textDirection: TextDirection.rtl, children: [
              Expanded(
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ColoredBox(
                          color: const Color(0xfff2f5f6),
                          child: Stack(fit: StackFit.expand, children: [
                            if (urls.isEmpty)
                              const Icon(Icons.image_outlined)
                            else ...[
                              GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: open,
                                  child: widget.photo(urls[i])),
                              const Positioned(
                                  right: 5,
                                  bottom: 5,
                                  child: IgnorePointer(
                                      child: ColoredBox(
                                          color: Colors.black54,
                                          child: Icon(Icons.fullscreen,
                                              color: Colors.white)))),
                              if (urls.length > 1) ...[
                                arrow(true),
                                arrow(false),
                                Positioned(
                                    bottom: 9,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                        child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                          for (int n = 0; n < urls.length; n++)
                                            Icon(Icons.circle,
                                                size: 11,
                                                color: n == i
                                                    ? _teal
                                                    : Colors.blueGrey.shade200)
                                        ])))
                              ]
                            ]
                          ])))),
              const SizedBox(width: 8),
              Expanded(
                  flex: 1,
                  child: Column(children: [
                    Expanded(
                        flex: 3,
                        child: field('اسم الجهاز',
                            (item['name'] ?? 'غير محدد').toString())),
                    const SizedBox(height: 9),
                    Expanded(flex: 3, child: field('سعر الجهاز', widget.price)),
                    const SizedBox(height: 9),
                    Expanded(
                        flex: 5,
                        child: field(
                            'تفاصيل أخرى',
                            details.isNotEmpty
                                ? details
                                : s.hasError
                                    ? 'تعذّر تحميل التفاصيل'
                                    : s.connectionState ==
                                            ConnectionState.waiting
                                        ? '…'
                                        : '—',
                            details: true))
                  ])),
            ]));
      });
}

class _Viewer extends StatefulWidget {
  final List<String> urls;
  final int initial;
  final PhotoBuilder photo;
  const _Viewer(this.urls, this.initial, this.photo);
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late int i = widget.initial;
  late final pages = PageController(initialPage: i, keepPage: false);
  bool zoom = false;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
          child: Column(children: [
        Align(
            alignment: Alignment.centerRight,
            child: IconButton(
                tooltip: 'إغلاق الصور',
                onPressed: () => Navigator.pop(context, i),
                icon: const Icon(Icons.close, color: Colors.white))),
        Expanded(
            child: PageView.builder(
                controller: pages,
                itemCount: widget.urls.length,
                physics: zoom ? const NeverScrollableScrollPhysics() : null,
                onPageChanged: (v) => setState(() {
                      i = v;
                      zoom = false;
                    }),
                itemBuilder: (_, n) =>
                    _ZoomImage(widget.urls[n], widget.photo, (v) {
                      if (mounted && i == n && zoom != v)
                        setState(() => zoom = v);
                    }))),
        if (widget.urls.length > 1)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (int n = 0; n < widget.urls.length; n++)
                  GestureDetector(
                      onTap: () => pages.jumpToPage(n),
                      child: Container(
                          width: 64,
                          height: 64,
                          margin: const EdgeInsets.all(4),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                              border: Border.all(
                                  color: n == i
                                      ? Colors.tealAccent
                                      : Colors.transparent,
                                  width: 3),
                              borderRadius: BorderRadius.circular(9)),
                          child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: widget.photo(widget.urls[n]))))
              ]))
      ])));
}

class _ZoomImage extends StatefulWidget {
  final String url;
  final PhotoBuilder photo;
  final ValueChanged<bool> changed;
  const _ZoomImage(this.url, this.photo, this.changed);
  @override
  State<_ZoomImage> createState() => _ZoomImageState();
}

class _ZoomImageState extends State<_ZoomImage> {
  final matrix = TransformationController();
  bool get zoomed => matrix.value.getMaxScaleOnAxis() > 1.01;
  @override
  void dispose() {
    matrix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
      transformationController: matrix,
      maxScale: 5,
      panEnabled: zoomed,
      onInteractionEnd: (_) {
        if (!zoomed) matrix.value = Matrix4.identity();
        setState(() {});
        widget.changed(zoomed);
      },
      child: widget.photo(widget.url));
}
