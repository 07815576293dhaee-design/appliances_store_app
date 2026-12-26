import 'package:flutter/material.dart';

class CashItemPager extends StatefulWidget {
  const CashItemPager(
      {super.key,
      required this.ids,
      required this.pending,
      required this.builder});
  final List<String> ids;
  final Set<String> pending;
  final IndexedWidgetBuilder builder;
  @override
  State<CashItemPager> createState() => _CashItemPagerState();
}

class _CashItemPagerState extends State<CashItemPager> {
  late final PageController pages;
  late int index;
  @override
  void initState() {
    super.initState();
    index = widget.ids.indexWhere(widget.pending.contains);
    if (index < 0) index = 0;
    pages = PageController(initialPage: index, keepPage: false);
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CashItemPager old) {
    super.didUpdateWidget(old);
    if (widget.ids.isEmpty || old.ids.isEmpty) {
      index = 0;
      return;
    }
    final id = old.ids[index];
    var next = widget.ids.indexOf(id);
    final resolved = old.pending.contains(id) && !widget.pending.contains(id);
    if (next < 0) next = index.clamp(0, widget.ids.length - 1);
    if (resolved && widget.pending.isNotEmpty) {
      final start = widget.ids.contains(id) ? next + 1 : next;
      for (int i = 0; i < widget.ids.length; i++) {
        final candidate = (start + i) % widget.ids.length;
        if (widget.pending.contains(widget.ids[candidate])) {
          next = candidate;
          break;
        }
      }
    }
    if (next == index) return;
    index = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !pages.hasClients || index != next) return;
      if (resolved && (pages.page! - next).abs() <= 1.01) {
        pages.animateToPage(next,
            duration: const Duration(milliseconds: 270), curve: Curves.easeOut);
      } else {
        pages.jumpToPage(next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.ids.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Column(children: [
      SizedBox(
          height: 96 + 210 * scale.clamp(1.0, 2.0),
          child: PageView.builder(
              controller: pages,
              itemCount: widget.ids.length,
              onPageChanged: (i) {
                if (mounted && i < widget.ids.length) setState(() => index = i);
              },
              itemBuilder: (context, i) => SingleChildScrollView(
                  primary: false, child: widget.builder(context, i)))),
      if (widget.ids.length > 1)
        Text('${index + 1} / ${widget.ids.length}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87)),
    ]);
  }
}
