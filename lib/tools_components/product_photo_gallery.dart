import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const productPhotoLimit = 4;

List<String> productImageUrls(Map<String, dynamic> data,
    {String fallback = ''}) {
  final gallery = data['imageUrls'];
  if (gallery is Iterable) {
    final urls = gallery
        .whereType<String>()
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toSet()
        .take(productPhotoLimit)
        .toList(growable: false);
    if (urls.isNotEmpty) return urls;
  }
  final primary = (data['imagePath'] ?? '').toString().trim();
  final legacy = primary.isNotEmpty ? primary : fallback.trim();
  return legacy.isEmpty ? const [] : [legacy];
}

Future<void> showProductPhotoViewer(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
}) async {
  if (urls.isEmpty) return;
  await showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (context) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: ProductPhotoGallery(
                imageUrls: urls,
                initialIndex: initialIndex,
                fullscreen: true,
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                color: Colors.white,
                tooltip: 'إغلاق الصور',
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ProductPhotoGallery extends StatefulWidget {
  const ProductPhotoGallery({
    super.key,
    required this.imageUrls,
    this.initialIndex = 0,
    this.fullscreen = false,
    this.onImageTap,
    this.placeholder =
        const Icon(Icons.hide_image_outlined, color: Colors.blueGrey),
  });

  final List<String> imageUrls;
  final int initialIndex;
  final bool fullscreen;
  final ValueChanged<int>? onImageTap;
  final Widget placeholder;

  @override
  State<ProductPhotoGallery> createState() => _ProductPhotoGalleryState();
}

class _ProductPhotoGalleryState extends State<ProductPhotoGallery> {
  late int _index;
  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    _index = widget.imageUrls.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.imageUrls.length - 1);
    _controller = PageController(initialPage: _index, keepPage: false);
  }

  @override
  void didUpdateWidget(ProductPhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(oldWidget.imageUrls, widget.imageUrls)) return;
    _index = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients) _controller.jumpToPage(0);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    final next = (_index + 1) % widget.imageUrls.length;
    if (next == 0) {
      _controller.jumpToPage(0);
    } else {
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _photo(int index) {
    final photo = CachedNetworkImage(
      imageUrl: widget.imageUrls[index],
      fit: BoxFit.contain,
      memCacheWidth: widget.fullscreen ? null : 384,
      placeholder: (_, __) => const Center(
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      errorWidget: (_, __, ___) => widget.placeholder,
    );
    if (widget.fullscreen && widget.imageUrls.length == 1) {
      return InteractiveViewer(maxScale: 5, child: Center(child: photo));
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final onImageTap = widget.onImageTap;
        if (onImageTap != null) {
          onImageTap(index);
        } else if (!widget.fullscreen) {
          showProductPhotoViewer(context, widget.imageUrls,
              initialIndex: index);
        } else {
          showProductPhotoViewer(context, [widget.imageUrls[index]]);
        }
      },
      child: Center(child: photo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.imageUrls.length;
    if (count == 0) return Center(child: widget.placeholder);
    if (count == 1) return _photo(0);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final icon = rtl ? Icons.chevron_left : Icons.chevron_right;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: count,
          onPageChanged: (index) => setState(() => _index = index),
          itemBuilder: (_, index) => _photo(index),
        ),
        PositionedDirectional(
          end: 2,
          top: widget.fullscreen ? null : 2,
          bottom: widget.fullscreen ? 2 : null,
          child: Tooltip(
            message: 'الصورة التالية (${_index + 1} من $count)',
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _next,
                child: SizedBox.square(
                  dimension: widget.fullscreen ? 48 : 30,
                  child: Icon(icon,
                      color: Colors.white, size: widget.fullscreen ? 28 : 21),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
