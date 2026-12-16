import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'product_photo_gallery.dart';
import 'stock_depleted_strip.dart';

typedef ProductPublication = ({String id, Map<String, dynamic> data});

String _text(Map<String, dynamic> data, String key) =>
    (data[key] ?? '').toString().trim();

String _name(Map<String, dynamic> data) {
  final title = _text(data, 'toolName');
  return title.isNotEmpty ? title : _text(data, 'partName');
}

num? _amount(Map<String, dynamic> data, String key) {
  final value = _text(data, key)
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
        final code = match[0]!.codeUnitAt(0);
        return (code >= 0x6f0 ? code - 0x6f0 : code - 0x660).toString();
      })
      .replaceAll(RegExp(r'[,٬\s]'), '')
      .replaceAll('٫', '.');
  final amount = num.tryParse(value);
  return amount != null && amount.isFinite && amount >= 0 ? amount : null;
}

bool _isInstallment(ProductPublication publication) =>
    publication.data['isInstallment'] == true;

bool _isAppliance(Map<String, dynamic> data) =>
    _text(data, 'phoneName') == 'كهربائيات';

String _storage(Map<String, dynamic> data) {
  final storage = _text(data, 'internalStorage');
  return storage.isNotEmpty ? storage : _text(data, 'capacity');
}

String _memoryLabel(String value) =>
    RegExp(r'^[0-9٠-٩۰-۹]+(?:[.٫][0-9٠-٩۰-۹]+)?$').hasMatch(value)
        ? '$value GB'
        : value;

num? _promotion(Map<String, dynamic> data) =>
    data['isPromoted'] == true ? _amount(data, 'promoReward') : null;

class MerchantProduct {
  const MerchantProduct(this.primary, {this.linked});

  final ProductPublication primary;
  final ProductPublication? linked;

  ProductPublication? get cash => _isInstallment(primary) ? linked : primary;

  ProductPublication? get installment =>
      _isInstallment(primary) ? primary : linked;

  static List<MerchantProduct> group(List<ProductPublication> publications) {
    final byGroup = <String, List<ProductPublication>>{};
    for (final publication in publications) {
      final group = _text(publication.data, 'syncGroupId');
      if (group.isNotEmpty) {
        (byGroup[group] ??= []).add(publication);
      }
    }

    final displayedIds = <String>{};
    final products = <MerchantProduct>[];
    for (final publication in publications) {
      if (!displayedIds.add(publication.id)) continue;
      final group = byGroup[_text(publication.data, 'syncGroupId')];
      if (group != null && group.length == 2) {
        final sibling =
            group.first.id == publication.id ? group.last : group.first;
        if (_isInstallment(publication) != _isInstallment(sibling) &&
            _sameProduct(publication.data, sibling.data)) {
          displayedIds.add(sibling.id);
          products.add(
            _isInstallment(publication)
                ? MerchantProduct(sibling, linked: publication)
                : MerchantProduct(publication, linked: sibling),
          );
          continue;
        }
      }
      products.add(MerchantProduct(publication));
    }
    return products;
  }

  static bool _sameProduct(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
  ) {
    final appliance = _isAppliance(first);
    if (appliance != _isAppliance(second) ||
        _name(first) != _name(second) ||
        _amount(first, 'quantity') != _amount(second, 'quantity') ||
        _promotion(first) != _promotion(second)) {
      return false;
    }
    // Keep separately edited details visible and editable on their own cards.
    const shared = ['brand', 'model', 'details', 'quality', 'function'];
    return shared.every((key) => _text(first, key) == _text(second, key)) &&
        listEquals(productImageUrls(first), productImageUrls(second)) &&
        (appliance
            ? _text(first, 'capacity') == _text(second, 'capacity')
            : _text(first, 'ram') == _text(second, 'ram') &&
                _storage(first) == _storage(second));
  }
}

const _ink = Color(0xFF112340);
const _muted = Color(0xFF526780);
const _teal = Color(0xFF007C88);
const _amber = Color(0xFFA95700);
const _purple = Color(0xFF632986);
const _red = Color(0xFFAC303D);
const _outline = Color(0xFFD1DFEC);
final _priceFormat = NumberFormat('#,##0.##', 'en');

String _money(num amount) => '${_priceFormat.format(amount)} د.ع';

class MerchantProductCard extends StatelessWidget {
  const MerchantProductCard({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onDelete,
    required this.onImageTap,
  });

  final MerchantProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<String> onImageTap;

  @override
  Widget build(BuildContext context) {
    final data = product.primary.data;
    final appliance = _isAppliance(data);
    final brand = _text(data, 'brand');
    final model = _text(data, 'model');
    final name = _name(data);
    final images = productImageUrls(data);
    final details = _text(data, 'details');
    final quantity = _amount(data, 'quantity') ?? 0;
    final cash = product.cash;
    final cashPrice = cash == null ? null : _amount(cash.data, 'price');
    final installment = product.installment;
    final total = installment == null
        ? null
        : _amount(installment.data, 'installmentPrice');
    final monthly = installment == null
        ? null
        : _amount(installment.data, 'monthlyInstallment');
    final savedMonths =
        installment == null ? null : _amount(installment.data, 'monthsCount');
    final months = savedMonths != null && savedMonths > 0
        ? savedMonths.toInt()
        : total != null && monthly != null && total > 0 && monthly > 0
            ? (total / monthly).ceil()
            : null;
    final promotion = _promotion(data);
    final ram = _memoryLabel(_text(data, 'ram'));
    final storage = _memoryLabel(_storage(data));
    final capacity = _text(data, 'capacity');
    final quality = _text(data, 'quality');
    final function = _text(data, 'function');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        color: Colors.white,
        shadowColor: const Color(0x44526D8C),
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Color(0xFFE0EAF3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (quantity <= 0) const StockDepletedStrip(),
            Opacity(
              opacity: quantity > 0 ? 1 : .72,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width =
                            (constraints.maxWidth * .32).clamp(56.0, 102.0);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    appliance ? 'كهربائيات' : 'هواتف',
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    name.isEmpty ? 'جهاز' : name,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 16,
                                      height: 1.18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: width,
                              height: width * .9,
                              child: Material(
                                color: const Color(0xFFF0F4F9),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(color: _outline),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Semantics(
                                  label:
                                      name.isEmpty ? 'صور الجهاز' : 'صور $name',
                                  child: ProductPhotoGallery(
                                    imageUrls: images,
                                    onImageTap: images.length == 1
                                        ? (index) => onImageTap(images[index])
                                        : null,
                                    placeholder: Icon(
                                      appliance
                                          ? Icons.local_laundry_service_outlined
                                          : Icons.phone_android_outlined,
                                      color: _muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    if (brand.isNotEmpty || model.isNotEmpty)
                      _FieldRow([
                        if (brand.isNotEmpty) _ProductField('الماركة', brand),
                        if (model.isNotEmpty)
                          _ProductField('رقم الموديل', model),
                      ]),
                    if (appliance && capacity.isNotEmpty)
                      _FieldRow([_ProductField('السعة أو المقاس', capacity)]),
                    if (!appliance && (ram.isNotEmpty || storage.isNotEmpty))
                      _FieldRow([
                        if (ram.isNotEmpty) _ProductField('الرام', ram),
                        if (storage.isNotEmpty)
                          _ProductField('الذاكرة الداخلية', storage),
                      ]),
                    if (quality.isNotEmpty || function.isNotEmpty)
                      _FieldRow([
                        if (quality.isNotEmpty)
                          _ProductField('الحالة', quality),
                        if (function.isNotEmpty)
                          _ProductField('الوظيفة', function),
                      ]),
                    _FieldRow([
                      if (cashPrice != null)
                        _ProductField(
                          'السعر النقدي',
                          _money(cashPrice),
                          color: _amber,
                          background: const Color(0xFFFFF2DD),
                          border: false,
                          prominent: true,
                        ),
                      _ProductField(
                        'عدد القطع',
                        quantity > 0
                            ? '${_priceFormat.format(quantity)} قطع'
                            : '0',
                        color: quantity > 0 ? _teal : _red,
                        background: quantity > 0
                            ? const Color(0xFFE3F5F4)
                            : const Color(0xFFFFEEEE),
                        border: false,
                        prominent: true,
                      ),
                    ]),
                    if ((total != null && total > 0) ||
                        (monthly != null && monthly > 0))
                      _FieldRow([
                        if (total != null && total > 0)
                          _ProductField(
                            'إجمالي الأقساط',
                            _money(total),
                            color: _purple,
                            background: const Color(0xFFF3EBFA),
                            border: false,
                          ),
                        if (monthly != null && monthly > 0)
                          _ProductField(
                            'القسط الشهري',
                            [
                              _money(monthly),
                              if (months != null && months > 0) '× $months شهر',
                            ].join(' '),
                            color: _purple,
                            background: const Color(0xFFF3EBFA),
                            border: false,
                          ),
                      ]),
                    if (promotion != null && promotion > 0)
                      _FieldRow([
                        _ProductField(
                          'مكافأة الترويج',
                          _money(promotion),
                          color: _purple,
                          background: const Color(0xFFF3EBFA),
                          border: false,
                        ),
                      ]),
                    if (details.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: _ProductNotes(details),
                      ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: onEdit,
                            style: FilledButton.styleFrom(
                              backgroundColor: _teal,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const _ActionLabel(
                                Icons.edit_outlined, 'تعديل'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: onDelete,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _red,
                              backgroundColor: const Color(0xFFFFF7F7),
                              side: const BorderSide(color: _red),
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child:
                                const _ActionLabel(Icons.delete_outline, 'حذف'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow(this.fields);

  final List<_ProductField> fields;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: fields.length == 1
            ? fields.single
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: fields[0]),
                    const SizedBox(width: 8),
                    Expanded(child: fields[1]),
                  ],
                ),
              ),
      );
}

class _ProductField extends StatelessWidget {
  const _ProductField(
    this.label,
    this.value, {
    this.color = _ink,
    this.background = const Color(0xFFF6F9FC),
    this.border = true,
    this.prominent = false,
  });

  final String label;
  final String value;
  final Color color;
  final Color background;
  final bool border;
  final bool prominent;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          border: border ? Border.all(color: _outline) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: border ? _muted : color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: prominent ? 14 : 12,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
          ],
        ),
      );
}

class _ProductNotes extends StatefulWidget {
  const _ProductNotes(this.text);

  final String text;

  @override
  State<_ProductNotes> createState() => _ProductNotesState();
}

class _ProductNotesState extends State<_ProductNotes> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(
          const TextStyle(color: _ink, fontSize: 12, height: 1.25),
        );
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final painter = TextPainter(
      text: TextSpan(text: 'تفاصيل', style: style),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: strut,
      maxLines: 1,
    );
    final lineHeight = painter.preferredLineHeight;
    painter.dispose();
    return InputDecorator(
      decoration: InputDecoration(
        labelText: 'تفاصيل أخرى',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: const TextStyle(
          color: _muted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _outline),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        isDense: true,
      ),
      child: SizedBox(
        height: lineHeight,
        child: Scrollbar(
          controller: _controller,
          thickness: 2,
          radius: const Radius.circular(3),
          child: SingleChildScrollView(
            key: const ValueKey('merchant-product-notes'),
            controller: _controller,
            primary: false,
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Text(widget.text, style: style, strutStyle: strut),
          ),
        ),
      ),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17),
            const SizedBox(width: 5),
            Text(label),
          ],
        ),
      );
}
