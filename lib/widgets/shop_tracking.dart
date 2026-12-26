import 'cash_product.dart';
import 'cash_item_pager.dart';
import '../views/shop_account.dart' show accountRequest, shopReceiptChanges;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

enum Stage {
  shop('تم التجهيز', 0xff096027, 0xffbcf6da),
  warehouse('في المجمع', 0xff064d91, 0xffd6edff),
  courier('بعهدة المندوب', 0xff974400, 0xffffdda0),
  delivered('تم التسليم للزبون', 0xff096027, 0xffd9f8d6),
  refused('مسترجعة', 0xffa10e13, 0xffffdada),
  syncing('بانتظار التحديث', 0xff4e5662, 0xffeeeeee);

  const Stage(this.label, this.ink, this.fill);
  final String label;
  final int ink, fill;
}

int _number(dynamic v) => int.tryParse('$v'.replaceAll(',', '')) ?? 0;
String _money(int n) => '${NumberFormat('#,##0', 'en_US').format(n)} د.ع';
const _teal = Color(0xff00574e);

class TrackingLine {
  final Map item;
  final String id;
  final String name, photo;
  final int count, price;
  final int? net;
  final Stage stage;
  TrackingLine(this.item, this.id, this.name, this.photo, this.count,
      this.price, this.net, this.stage);
}

List<TrackingLine> trackingLines(Map data, [ClosedUnits closed = const {}]) {
  final rows = <TrackingLine>[];
  final marks = data['adminPreparedLines'] as Map? ?? {};
  final reservation = marks['directReservation'] ?? marks['dispatch'];
  final tracking = data['shopTracking'];
  final items = data['items'] as List?;
  final raw = items == null || items.isEmpty ? [data] : items;
  for (final (index, item) in raw.indexed) {
    if (item is! Map) continue;
    final id = item['offerId'];
    final key =
        id is String && id.isNotEmpty && !id.contains('/') && id.length <= 160
            ? 'offer:$id'
            : 'legacy:$index';
    final decision = marks['decision:$key'];
    if (decision?['removed'] == true ||
        decision?['replacement'] == true ||
        data['merchantOutOfStockLines']?[key] == true ||
        data['status'] == 'out_of_stock') {
      continue;
    }
    final prepared = data['merchantPreparedLines']?[key] == true ||
        marks[key] == true ||
        const ['prepared', 'in_warehouse', 'delivered', 'completed']
            .contains(data['status']);
    if (!prepared) continue;
    final qty = _number(item['quantity'] ?? 1);
    if (qty <= 0) continue;
    final price = _number(item['price']);
    final linked = reservation?['lines']?['$index'];
    final counts = linked != null &&
            linked['lineKey'] == key &&
            tracking?['path'] == reservation['path']
        ? tracking?['lines']?['$index']
        : null;
    final parts = <Stage, int>{};
    if (counts is Map) {
      for (final stage in [
        Stage.warehouse,
        Stage.courier,
        Stage.delivered,
        Stage.refused
      ]) {
        final n = _number(counts[stage.name]);
        if (n > 0) parts[stage] = n;
      }
    }
    if (parts.values.fold(0, (a, b) => a + b) != qty) {
      parts.clear();
      final stage = linked != null
          ? Stage.syncing
          : marks[key] == true ||
                  item['inWarehouse'] == true ||
                  data['inWarehouse'] == true ||
                  data['status'] == 'in_warehouse'
              ? Stage.warehouse
              : Stage.shop;
      parts[stage] = qty;
    }
    final fee = item['commission']?['unitFee'] ?? counts?['unitFee'];
    for (final e in parts.entries) {
      final paid = closed[(
            data['orderId']?.toString() ?? '',
            key,
            reservation?['path']?.toString() ?? '',
            e.key
          )] ??
          const <String>{};
      final keys = linked?['keys'];
      final confirmed =
          keys is List ? keys.where(paid.contains).toSet().length : 0;
      final remaining = e.value - confirmed;
      if (remaining <= 0) continue;
      final net = e.key == Stage.syncing
          ? null
          : e.key != Stage.delivered
              ? 0
              : fee is int && fee >= 0 && fee <= price
                  ? (price - fee) * remaining
                  : null;
      rows.add(TrackingLine({
        ...item,
        'unitOrigin': item['unitOrigin'] ??
            (data['orderId'] ?? '').toString() + ':' + index.toString()
      },
          (data['orderId'] ?? '').toString() + ':' + key + ':' + e.key.name,
          '${item['name'] ?? 'قطعة'}',
          '${item['imagePath'] ?? ''}',
          remaining,
          price,
          net,
          e.key));
    }
  }
  return rows;
}

typedef ClosedUnits = Map<(String, String, String, Stage), Set<String>>;
ClosedUnits closedUnits(Map response) {
  final result = <(String, String, String, Stage), Set<String>>{};
  void add(Map row, Stage stage) {
    final ref = row['tracking'];
    if (ref is! Map ||
        ref['unit'] is! String ||
        ref['order'] is! String ||
        ref['line'] is! String ||
        ref['path'] is! String) return;
    (result[(
      ref['order'] as String,
      ref['line'] as String,
      ref['path'] as String,
      stage
    )] ??= <String>{})
        .add(ref['unit']);
  }

  for (final batch in response['done'] as List? ?? []) {
    if (_number(batch['received']) > 0)
      for (final row in batch['lines'] as List? ?? []) {
        add(row, Stage.delivered);
      }
  }
  for (final row in response['history'] as List? ?? []) {
    if (_number(row['received']) > 0) add(row, Stage.refused);
  }
  return result;
}

Map<String, List<Map>> trackingGroups(List<Map> orders, ClosedUnits closed) {
  final groups = <String, List<Map>>{};
  for (final d in orders) {
    if (d['orderType'] == 'installment' ||
        d['isInstallment'] == true ||
        const ['cancelled', 'canceled', 'rejected'].contains(d['status']))
      continue;
    final batch = d['fulfillmentBatchId'], cart = d['cartSubmissionId'];
    final key = batch is String && batch.isNotEmpty
        ? 'batch:$batch'
        : cart is String && cart.isNotEmpty
            ? 'cart:${d["customerUid"]}:$cart'
            : 'order:${d["orderId"]}';
    (groups[key] ??= []).add(d);
  }
  groups.removeWhere((_, docs) =>
      docs.any((d) => const ['pending', 'accepted'].contains(d['status'])) ||
      !docs.any((d) => trackingLines(d, closed).isNotEmpty));
  return groups;
}

class ShopTrackingList extends StatefulWidget {
  final String phone;
  final List<Map> orders;
  final PhotoBuilder image;
  const ShopTrackingList(
      {super.key,
      required this.phone,
      required this.orders,
      required this.image});
  @override
  State<ShopTrackingList> createState() => _ShopTrackingListState();
}

class _ShopTrackingListState extends State<ShopTrackingList>
    with WidgetsBindingObserver {
  ClosedUnits closed = {};
  int generation = 0;
  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    shopReceiptChanges.addListener(load);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    shopReceiptChanges.removeListener(load);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final id = ++generation;
    try {
      final response = await accountRequest({'phone': widget.phone});
      if (!mounted || generation != id) return;
      setState(() {
        loading = false;
        error = response['trackingVersion'] == 1
            ? null
            : 'بانتظار تحديث خدمة ربط الاستلامات';
        closed = closedUnits(response);
      });
    } catch (_) {
      if (mounted && generation == id)
        setState(() {
          loading = false;
          error = 'تعذّر تحديث الاستلامات. اسحب للتحديث';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final entries = trackingGroups(widget.orders, closed).entries.toList();
    return Column(children: [
      if (error != null)
        TextButton.icon(
            onPressed: load,
            icon: const Icon(Icons.refresh),
            label: Text(error!)),
      Expanded(
          child: RefreshIndicator(
              onRefresh: load,
              child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(9),
                  itemCount: entries.isEmpty ? 1 : entries.length,
                  itemBuilder: (_, i) {
                    if (entries.isEmpty)
                      return const Padding(
                          padding: EdgeInsets.only(top: 64),
                          child: Center(child: Text('لا توجد طلبات للمتابعة')));
                    final e = entries[i], id = e.key.split(':').last;
                    return ShopTrackingCard(
                        key: ValueKey(e.key),
                        code: (id.length > 8 ? id.substring(id.length - 8) : id)
                            .toUpperCase(),
                        orders: e.value,
                        closed: closed,
                        image: widget.image);
                  })))
    ]);
  }
}

class ShopTrackingCard extends StatelessWidget {
  final String code;
  final List<Map> orders;
  final PhotoBuilder image;
  final ClosedUnits closed;
  const ShopTrackingCard(
      {super.key,
      required this.code,
      required this.orders,
      required this.image,
      this.closed = const {}});
  @override
  Widget build(BuildContext context) {
    final rows = [for (final d in orders) ...trackingLines(d, closed)]
      ..sort((a, b) {
        final byOrigin = a.item['unitOrigin']
            .toString()
            .compareTo(b.item['unitOrigin'].toString());
        if (byOrigin != 0) return byOrigin;
        final ordinal = _number(a.item['unitOrdinal'])
            .compareTo(_number(b.item['unitOrdinal']));
        return ordinal != 0 ? ordinal : a.stage.index.compareTo(b.stage.index);
      });
    if (rows.isEmpty) return const SizedBox.shrink();
    final dates = orders
        .map((d) =>
            d['createdAt'] ??
            d['preparedAt'] ??
            d['merchantResolvedAt'] ??
            d['inventoryDeductedAt'])
        .whereType<Timestamp>()
        .toList()
      ..sort();
    final date = dates.isEmpty
        ? '—'
        : DateFormat('dd/MM/yyyy', 'en_US')
            .format(dates.first.toDate().toLocal());
    final resolved = rows
        .every((r) => r.stage == Stage.delivered || r.stage == Stage.refused);
    final returns = rows
        .where((r) => r.stage == Stage.refused)
        .fold<int>(0, (n, r) => n + r.count);
    final net = rows.any((r) => r.net == null)
        ? 'قيد المراجعة'
        : _money(rows.fold<int>(0, (n, r) => n + r.net!));
    final gross = rows
        .where((r) => r.stage != Stage.refused)
        .fold<int>(0, (n, r) => n + r.count * r.price);
    final units = [
      for (final row in rows)
        for (int i = 0; i < row.count; i++) row
    ];
    Widget summary(String title, String value, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 14,
                      color: color,
                      fontWeight: FontWeight.bold))),
          const SizedBox(width: 6),
          Flexible(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: TextStyle(
                          fontSize: 17,
                          color: color,
                          fontWeight: FontWeight.bold))))
        ]));
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _teal, width: 1.5),
                borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: const Color(0xffc8f2ed),
                      borderRadius: BorderRadius.circular(9)),
                  child: DefaultTextStyle(
                      style: const TextStyle(
                          color: _teal,
                          fontWeight: FontWeight.bold,
                          fontSize: 15),
                      child: Row(children: [
                        Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text('الزبون #$code'))),
                        const SizedBox(width: 5),
                        Text(date),
                        const SizedBox(width: 4),
                        const Icon(Icons.calendar_month, color: _teal, size: 18)
                      ]))),
              CashItemPager(
                  ids: [
                    for (final r in rows)
                      for (int i = 0; i < r.count; i++) '${r.id}:$i'
                  ],
                  pending: const {},
                  builder: (_, i) {
                    final r = units[i], stage = r.stage;
                    final icon = switch (stage) {
                      Stage.shop => Icons.check_circle,
                      Stage.warehouse => Icons.warehouse,
                      Stage.courier => Icons.local_shipping,
                      Stage.delivered => Icons.done_all,
                      Stage.refused => Icons.undo,
                      Stage.syncing => Icons.sync
                    };
                    return Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _teal)),
                        child: Column(children: [
                          CashProduct(
                              key: ValueKey(r.id),
                              item: r.item,
                              price: _money(r.price),
                              photo: image),
                          const SizedBox(height: 10),
                          Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                  color: Color(stage.fill),
                                  borderRadius: BorderRadius.circular(10)),
                              child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(icon, color: Color(stage.ink)),
                                    const SizedBox(width: 7),
                                    Flexible(
                                        child: Text(stage.label,
                                            style: TextStyle(
                                                color: Color(stage.ink),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 17)))
                                  ]))
                        ]));
                  }),
              const Divider(),
              if (resolved) ...[
                summary('صافي مستحقاتي بعد خصم العمولة', net, _teal),
                summary(
                    'عدد القطع المسترجعة', '$returns', const Color(0xffad2929))
              ] else
                summary('المبلغ الكلي', _money(gross), _teal)
            ])));
  }
}
