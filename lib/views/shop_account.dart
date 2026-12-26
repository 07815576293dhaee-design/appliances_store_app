import 'dart:async';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

final shopReceiptChanges = ValueNotifier<int>(0);

Future<Map> accountRequest(Map data) async {
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser ?? await auth.authStateChanges().first;
  if (user == null) throw StateError('سجّل الدخول أولاً');
  final read = const [null, 'read', 'shops'].contains(data['op']);
  for (var attempt = 0;; attempt++) {
    try {
      final token = await user
          .getIdToken(attempt == 1)
          .timeout(const Duration(seconds: 15));
      if (token == null || auth.currentUser?.uid != user.uid)
        throw StateError('تحقّق من تسجيل الدخول');
      final result =
          await requestAccountData(data, auth.app.options.projectId, token);
      if (auth.currentUser?.uid != user.uid) throw StateError('تغيّر الحساب');
      if (result['ok'] == true && ['pay', 'receive'].contains(data['op']))
        shopReceiptChanges.value++;
      return result;
    } catch (e) {
      debugPrint('ShopAccount: ${accountError(e)}');
      if (!read || attempt > 0 || e is StateError) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
  }
}

Future<Map> requestAccountData(Map data, String project, String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.postUrl(
        Uri.https('us-central1-$project.cloudfunctions.net', '/shopAccount'));
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.add(utf8.encode(jsonEncode({'data': data})));
    final response = await request.close().timeout(const Duration(seconds: 55));
    final raw = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 401)
      throw FirebaseAuthException(code: 'invalid-user-token');
    if (response.statusCode == 403)
      throw StateError('رفض الخادم صلاحية الوصول للحساب (403)');
    if (response.statusCode == 404) throw StateError('خدمة الحساب غير منشورة');
    if (response.statusCode >= 500)
      throw HttpException('HTTP ${response.statusCode}');
    final body = jsonDecode(raw);
    if (body is! Map) throw const FormatException();
    final result = body['result'] ?? body['data'];
    if (result is! Map) {
      final err = body['error'];
      throw StateError(err is Map && err['message'] is String
          ? err['message']
          : 'تعذّر تحديث الحساب (${response.statusCode})');
    }
    return result;
  } finally {
    client.close(force: true);
  }
}

String accountError(Object e) {
  if (e is StateError) return e.message;
  if (e is FirebaseAuthException) return 'تعذّر التحقق من الجلسة (${e.code})';
  if (e is TimeoutException) return 'تأخرت استجابة الحساب، حاول مجدداً';
  if (e is HandshakeException) return 'تعذّر الاتصال الآمن بالخادم';
  if (e is SocketException)
    return 'تعذّر الوصول لخادم الحساب. تحقق من الإنترنت';
  if (e is HttpException) return 'خطأ في خدمة الحساب (${e.message})';
  if (e is FormatException) return 'استجابة غير صالحة من خدمة الحساب';
  return 'تعذر تحميل الحساب (${e.runtimeType})';
}

const accountColor = Color(0xff091345);
const mint = Color(0xffcbd2ff);
String money(int n) => "${NumberFormat('#,##0', 'en_US').format(n)} د.ع";
String date(int ms) => ms == 0
    ? '—'
    : DateFormat('dd/MM/yyyy', 'en_US')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));
int total(Map data) =>
    (data['sales'] as List).fold<int>(0, (n, r) => n + (r['net'] as int));
Widget amountBox(String label, String amount) => Container(
    padding: const EdgeInsets.all(13),
    decoration:
        BoxDecoration(color: mint, borderRadius: BorderRadius.circular(12)),
    child: Row(children: [
      Expanded(
          child: Text(label,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: accountColor))),
      Flexible(
          child: FittedBox(
              child: Text(amount,
                  style: const TextStyle(
                      color: accountColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 21))))
    ]));

class AccountTile extends StatefulWidget {
  final String name, phone;
  final Widget Function(String) image;
  const AccountTile(
      {super.key,
      required this.name,
      required this.phone,
      required this.image});
  @override
  State<AccountTile> createState() => _TileState();
}

class _TileState extends State<AccountTile> {
  late Future<Map> data = fetch();
  Future<Map> fetch() => accountRequest({'phone': widget.phone});
  @override
  Widget build(BuildContext context) => Material(
      color: mint,
      shape: RoundedRectangleBorder(
          side: const BorderSide(color: Color(0xff85d7b4)),
          borderRadius: BorderRadius.circular(14)),
      child: InkWell(
          onTap: () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (_) => _Details(widget)));
            if (mounted) setState(() => data = fetch());
          },
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                const Row(children: [
                  Icon(Icons.account_balance_wallet_rounded,
                      color: Color(0xff895739), size: 36),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('مستحقاتي والمسترجعات',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 17))),
                  Icon(Icons.arrow_back_ios_new,
                      textDirection: TextDirection.ltr, color: accountColor)
                ]),
                const SizedBox(height: 12),
                FutureBuilder<Map>(
                    future: data,
                    builder: (context, s) {
                      if (s.hasError) {
                        return Column(children: [
                          Text(accountError(s.error!),
                              textAlign: TextAlign.center),
                          TextButton.icon(
                              onPressed: () => setState(() => data = fetch()),
                              icon: const Icon(Icons.refresh),
                              label: const Text('إعادة تحميل الحساب'))
                        ]);
                      }
                      if (!s.hasData) return const LinearProgressIndicator();
                      Widget metric(String title, String value) => Expanded(
                              child: Column(children: [
                            Text(title),
                            FittedBox(
                                child: Text(value,
                                    style: const TextStyle(
                                        color: accountColor,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)))
                          ]));
                      return Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(children: [
                            metric('صافي مستحقاتي', money(total(s.data!))),
                            const SizedBox(
                                height: 40, child: VerticalDivider()),
                            metric('المسترجعات',
                                '${s.data!['returns'].length} قطعة')
                          ]));
                    })
              ]))));
}

class PaymentGroups {
  final List<Map> office = [], held = [], history = [], review = [];
  PaymentGroups(Map d) {
    final byCycle = <(String, int), List<Map>>{};
    for (final b in (d['batches'] as List).cast<Map>()) {
      final key = (b['shop'] as String, b['cycle'] as int);
      byCycle.putIfAbsent(key, () => []).add(b);
    }
    final lines = <(String, int), List<Map>>{};
    for (final l in (d['sales'] as List).cast<Map>()) {
      final key = (l['shop'] as String, l['cycle'] as int);
      if (!byCycle.containsKey(key)) {
        office.add(l);
      } else {
        lines.putIfAbsent(key, () => []).add(l);
      }
    }
    for (final e in byCycle.entries) {
      final items = lines[e.key] ?? <Map>[];
      for (final b in e.value) {
        if (e.value.length != 1 ||
            b['blocked'] == true ||
            sum(items, 'net') != b['amount'] ||
            b['received'] != 0) {
          review.add(b);
          continue;
        }
        if ((b['agent'] ?? '').toString().isEmpty) {
          office.addAll(items);
          continue;
        }
        held.add({...b, 'lines': items});
      }
    }
    history.addAll((d['done'] as List).cast<Map>());
  }
  static int sum(List<Map> rows, String field) =>
      rows.fold<int>(0, (n, r) => n + (r[field] as int));
  int get officeTotal => sum(office, 'net');
  int get heldTotal => sum(held, 'amount');
  int get receivedTotal => sum(history, 'amount');
}

class _Details extends StatefulWidget {
  final AccountTile shop;
  const _Details(this.shop);
  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> with WidgetsBindingObserver {
  Map? data;
  String? error;
  bool busy = false, loading = false;
  Timer? sync;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sync = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted &&
          !busy &&
          !loading &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        load();
      }
    });
    load();
  }

  @override
  void dispose() {
    sync?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await accountRequest({'phone': widget.shop.phone});
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = accountError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> confirm(Map r, bool payment) async {
    if (busy || loading) return;
    final result = await showDialog<String>(
        context: context,
        builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: Text(
                    payment ? 'تأكيد استلام المبلغ' : 'تأكيد استلام القطعة'),
                content: Text(payment
                    ? 'هل استلمت فعلياً ${money(r['amount'])} من ${r['agentName']}؟\nعند الضغط على موافق، سيتم تأكيد الاستلام ونقل هذا الكارت إلى سجل التسديدات.'
                    : 'هل استلمت ${r['name']} من المندوب؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إلغاء')),
                  if (!payment)
                    TextButton(
                        onPressed: () => Navigator.pop(context, 'hold'),
                        child: const Text('استلام دون عرض للبيع')),
                  if (payment || r['offer'] != null)
                    FilledButton(
                        onPressed: () => Navigator.pop(context, 'yes'),
                        child: Text(payment ? 'موافق' : 'سليمة، إرجاع للمخزون'))
                ])));
    if (result == null || !mounted || busy) return;
    setState(() => busy = true);
    try {
      await accountRequest({
        'phone': widget.shop.phone,
        'shop': r['shop'],
        'op': payment ? 'pay' : 'receive',
        'token': r['token'],
        'id': r['id'],
        'manifest': r['manifest'],
        'restock': !payment && result == 'yes'
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(payment
                ? 'تم نقل الدفعة إلى سجل التسديدات'
                : 'تم تأكيد الاستلام')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(accountError(e))));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await load();
      }
    }
  }

  Widget action(String text, VoidCallback? tap) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: accountColor,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10))),
          onPressed: busy || loading ? null : tap,
          child: Text(text, textAlign: TextAlign.center)));
  Widget product(Map r, bool pay, {bool history = false}) => Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.black26)),
      elevation: 0,
      child: Padding(
          padding: const EdgeInsets.all(9),
          child: Column(children: [
            Row(children: [
              widget.shop.image(r['photo']),
              const SizedBox(width: 9),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(r['name'],
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17)),
                    if (pay) ...[
                      Text('تاريخ البيع  ${date(r['at'])}'),
                      Text('سعر البيع  ${money(r['price'])}')
                    ] else
                      Text('طلب  ${r['code']}'),
                  ])),
              if (!pay)
                Flexible(
                    child: history
                        ? Text('تم الاستلام ✓\n${date(r['received'])}',
                            style: const TextStyle(color: Colors.green))
                        : r['manifest'] != ''
                            ? action('تأكيد الاستلام', () => confirm(r, false))
                            : Text(r['warehouse']
                                ? 'في المخزن'
                                : 'بانتظار عودة القطعة'))
            ]),
            if (pay) ...[
              const SizedBox(height: 6),
              amountBox('صافي المستحق', money(r['net']))
            ]
          ])));
  void history(bool pay) {
    final rows = data![pay ? 'done' : 'history'] as List;
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: FractionallySizedBox(
                heightFactor: .75,
                child: ListView(padding: const EdgeInsets.all(14), children: [
                  Text(pay ? 'سجل التسديدات' : 'سجل المسترجعات',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  if (rows.isEmpty) const Text('السجل فارغ'),
                  for (final r in rows)
                    if (pay)
                      ExpansionTile(
                          title: Text(money(r['amount'])),
                          subtitle: Text(date(r['received'])),
                          children: [
                            for (final l in r['lines']) product(l, true)
                          ])
                    else
                      product(r, false, history: true)
                ]))));
  }

  Widget thumb(String photo, {bool face = false}) {
    final size = face ? 46.0 : 38.0;
    Widget image() => photo.isEmpty
        ? Icon(face ? Icons.person : Icons.inventory_2_outlined,
            color: accountColor)
        : widget.shop.image(photo);
    return InkWell(
        onTap: photo.isEmpty
            ? null
            : () => showDialog<void>(
                context: context,
                builder: (c) => Dialog(
                    backgroundColor: Colors.black,
                    child: Stack(children: [
                      AspectRatio(
                          aspectRatio: 1,
                          child: InteractiveViewer(
                              maxScale: 5, child: FittedBox(child: image()))),
                      Positioned(
                          top: 0,
                          left: 0,
                          child: IconButton(
                              onPressed: () => Navigator.pop(c),
                              icon:
                                  const Icon(Icons.close, color: Colors.white)))
                    ]))),
        child: Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(face ? 25 : 7),
                border: Border.all(color: face ? gold : Colors.black26)),
            child: FittedBox(fit: BoxFit.cover, child: image())));
  }

  static const gold = Color(0xffffcf49);
  Widget txt(String s, [double size = 15, Color color = accountColor]) => Text(
      s,
      style:
          TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: size));
  Widget pair(Widget right, Widget left, {Color? color}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Row(children: [
        Expanded(flex: 6, child: right),
        const SizedBox(width: 5),
        Expanded(
            flex: 5,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: left))
      ]));
  Widget batchCard(Map b, List lines) {
    final paid = b['received'] != 0;
    final at = DateTime.fromMillisecondsSinceEpoch(b['at']);
    final stamp = DateFormat('dd/MM/yyyy hh:mm', 'en_US').format(at);
    final phone = b['agentPhone'] ?? '';
    final name = b['agentName'] ?? '';
    return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: accountColor, width: 1.3),
            borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          pair(
              txt(paid ? 'دفعة مستلمة' : 'دفعة للتسليم', 18),
              Container(
                  decoration: BoxDecoration(
                      color: const Color(0xffffdf95),
                      borderRadius: BorderRadius.circular(7)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  child: txt('وصل ${b["receiptNumber"] ?? "—"}')),
              color: const Color(0xffdedbff)),
          pair(
              Row(children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 18, color: accountColor),
                const SizedBox(width: 6),
                Expanded(child: txt('تاريخ الدفعة'))
              ]),
              txt(b['at'] == 0
                  ? '—'
                  : '\u2066$stamp ${at.hour < 12 ? "ص" : "م"}\u2069')),
          pair(
              Row(children: [
                thumb(data!['agentPhotos']?[b['agent']] ?? '', face: true),
                const SizedBox(width: 5),
                Expanded(
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                            name.isEmpty
                                ? 'المندوب غير متوفر'
                                : 'المندوب $name',
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: accountColor))))
              ]),
              TextButton.icon(
                  onPressed: phone.isEmpty
                      ? null
                      : () async {
                          await launchUrl(Uri(scheme: 'tel', path: phone));
                        },
                  icon: const Icon(Icons.phone, color: accountColor, size: 17),
                  label: txt(phone.isEmpty ? '—' : phone))),
          const Divider(height: 8),
          pair(txt('البضاعة'), txt('سعر البيع'),
              color: const Color(0xffe5e6f3)),
          for (final l in lines) ...[
            pair(
                Row(children: [
                  thumb(l['photo'] ?? ''),
                  const SizedBox(width: 6),
                  Expanded(child: txt(l['name'], 14))
                ]),
                txt(money(l['price']))),
            const Divider(height: 1)
          ],
          pair(txt('صافي مستحقاتي بعد خصم العمولة', 14),
              txt(money(b['amount']), 18),
              color: mint),
          const SizedBox(height: 6),
          Container(
              width: double.infinity,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: paid ? const Color(0xffbfdeff) : null,
                  gradient: paid
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xff0644da), Color(0xff6122ce)])),
              child: TextButton.icon(
                  onPressed:
                      paid || busy || loading ? null : () => confirm(b, true),
                  icon: Icon(Icons.check_circle,
                      color: paid ? accountColor : Colors.white),
                  label: txt(
                      paid
                          ? 'تم الاستلام\n${receiptTime(b["received"])}'
                          : 'تم الاستلام',
                      16,
                      paid ? accountColor : Colors.white)))
        ]));
  }

  Widget review(Map b, List<Map> sales) {
    final lines = sales
        .where((s) => s['shop'] == b['shop'] && s['cycle'] == b['cycle'])
        .toList();
    final net = lines.fold<int>(0, (n, s) => n + (s['net'] as int));
    final delta = (b['amount'] as int) - net;
    return Card(
        color: const Color(0xfffff6e6),
        child: ExpansionTile(
            title: txt('وصل ${b["receiptNumber"] ?? "—"} • قيد المراجعة'),
            subtitle: Text(
                'مبلغ الوصل ${money(b["amount"])}\nصافي المبيعات المطابقة ${money(net)}\n${delta == 0 ? "تحتاج بيانات الوصل إلى التحقق" : delta > 0 ? "الزيادة في الوصل" : "النقص في الوصل"} ${money(delta.abs())}\nخارج المجاميع لحين المطابقة',
                style: const TextStyle(color: Color(0xff763600))),
            children: [
              if (lines.isEmpty)
                const Text('لا توجد مبيعات مرتبطة بهذا الوصل')
              else
                for (final l in lines)
                  pair(txt(l['name']), txt(money(l['net'])))
            ]));
  }

  String searchText = '';
  String receiptTime(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '\u2066${DateFormat("dd/MM/yyyy hh:mm", "en_US").format(dt)} ${dt.hour < 12 ? "ص" : "م"}\u2069';
  }

  Widget officeCard(PaymentGroups groups) {
    return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            border: Border.all(color: accountColor),
            borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Container(
              width: double.infinity,
              alignment: Alignment.center,
              color: mint,
              padding: const EdgeInsets.all(10),
              child: txt('مبيعات بانتظار التسديد', 17)),
          pair(txt('البضاعة'), txt('سعر البيع'),
              color: const Color(0xffe5e6f3)),
          for (final l in groups.office) ...[
            pair(
                Row(children: [
                  thumb(l['photo'] ?? ''),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        txt(l['name'], 14),
                        Text(date(l['at']),
                            style: const TextStyle(fontSize: 12))
                      ]))
                ]),
                txt(money(l['price']))),
            const Divider(height: 1)
          ],
          pair(txt('صافي مستحقاتي بعد خصم العمولة', 14),
              txt(money(groups.officeTotal), 17),
              color: mint)
        ]));
  }

  Widget payments(Map d) {
    final groups = PaymentGroups(d);
    Widget metric(String title, int amount) => Expanded(
            child: Column(children: [
          FittedBox(fit: BoxFit.scaleDown, child: txt(title, 15, Colors.white)),
          FittedBox(child: txt(money(amount), 18, gold))
        ]));
    Widget list(String id, List<Widget> items) => RefreshIndicator(
        onRefresh: load,
        child: ListView(
            key: PageStorageKey(id),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(10),
            children: items));
    final q = searchText.trim();
    final results = groups.history.where((b) =>
        '${b["receiptNumber"] ?? ""} ${date(b["received"])} ${date(b["at"])}'
            .contains(q));
    return DefaultTabController(
        length: 2,
        child: Column(children: [
          ColoredBox(
              color: accountColor,
              child: TabBar(
                  labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                  indicatorColor: gold,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  onTap: (_) {
                    if (!busy && !loading) load();
                  },
                  tabs: [
                    for (final title in ['مستحقاتي المالية', 'سجل التسديدات'])
                      Tab(
                          child: FittedBox(
                              child: Text(title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15))))
                  ])),
          Expanded(
              child: TabBarView(children: [
            list('pending', [
              if (groups.held.isEmpty &&
                  groups.office.isEmpty &&
                  groups.review.isEmpty)
                const Center(child: Text('لا توجد مستحقات مالية')),
              for (final b in groups.held) batchCard(b, b['lines']),
              if (groups.office.isNotEmpty) officeCard(groups),
              for (final b in groups.review)
                review(b, (d['sales'] as List).cast<Map>()),
            ]),
            Column(children: [
              Padding(
                  padding: const EdgeInsets.all(10),
                  child: TextField(
                      onChanged: (v) => setState(() => searchText = v),
                      decoration: const InputDecoration(
                          hintText: 'رقم الوصل أو التاريخ',
                          suffixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                          isDense: true))),
              Expanded(
                  child: list('done-$q', [
                if (results.isEmpty)
                  Center(
                      child: Text(
                          q.isEmpty ? 'لا توجد استلامات' : 'لا توجد نتائج')),
                for (final b in results) batchCard(b, b['lines'])
              ]))
            ])
          ])),
          Container(
              color: accountColor,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Row(children: [
                metric(
                    'المستحقات',
                    groups.officeTotal +
                        groups.heldTotal +
                        groups.receivedTotal),
                const SizedBox(height: 40, child: VerticalDivider(color: gold)),
                metric('المستلم منها', groups.receivedTotal),
                const SizedBox(height: 40, child: VerticalDivider(color: gold)),
                metric('المتبقي', groups.officeTotal + groups.heldTotal)
              ]))
        ]));
  }

  Widget tab(bool pay) {
    if (pay) return payments(data!);
    final d = data!;
    final groups = <String, List<Map>>{};
    for (final r in d['returns']) {
      (groups['${r['manifest']}:${r['mobile']}'] ??= []).add(r);
    }
    for (final r in d['history']) {
      groups['${r['manifest']}:${r['mobile']}']?.add(r);
    }
    return RefreshIndicator(
        onRefresh: load,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              Text(widget.shop.name,
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ...[
                for (final group in groups.values) ...[
                  if (group.first['manifest'] != '')
                    Container(
                        color: mint,
                        child: ListTile(
                            title: Text('كشف رقم ${group.first['manifest']}'),
                            subtitle: Text('المندوب ${group.first['courier']}'),
                            trailing: IconButton(
                                icon: const Icon(Icons.phone,
                                    color: accountColor),
                                onPressed: () => launchUrl(Uri(
                                    scheme: 'tel',
                                    path: group.first['mobile'])))))
                  else
                    const Text('بانتظار الإرسال'),
                  for (final r in group)
                    product(r, false, history: r['received'] != 0)
                ],
                amountBox('المتبقي للاستلام', '${d['returns'].length} قطعة')
              ],
              OutlinedButton.icon(
                  onPressed: () => history(pay),
                  icon: const Icon(Icons.history),
                  label: Text(pay ? 'سجل التسديدات' : 'سجل المسترجعات'))
            ]));
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
          length: 2,
          child: Scaffold(
              backgroundColor: Colors.white,
              appBar: AppBar(
                  backgroundColor: accountColor,
                  foregroundColor: Colors.white,
                  title: const FittedBox(child: Text('مستحقاتي والمسترجعات')),
                  actions: [
                    IconButton(
                        onPressed: busy || loading ? null : load,
                        icon: const Icon(Icons.refresh))
                  ],
                  bottom: const TabBar(
                      labelPadding: EdgeInsets.zero,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white70,
                      indicatorColor: gold,
                      tabs: [
                        Tab(text: 'مستحقاتي المالية'),
                        Tab(text: 'البضائع المسترجعة')
                      ])),
              body: SafeArea(
                  child: error != null
                      ? Center(
                          child: TextButton(
                              onPressed: load,
                              child: Text('$error\nإعادة المحاولة')))
                      : data == null
                          ? const Center(child: CircularProgressIndicator())
                          : Column(children: [
                              if (busy || loading)
                                const LinearProgressIndicator(),
                              Expanded(
                                  child: TabBarView(
                                      children: [tab(true), tab(false)]))
                            ])))));
}
