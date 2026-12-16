import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'product_photo_gallery.dart';

class ProductPhoto {
  ProductPhoto.fromUrl(String url)
      : file = null,
        _url = url;
  ProductPhoto.fromFile(XFile picked) : file = picked;

  final XFile? file;
  String? _url;

  ImageProvider get preview => file == null
      ? CachedNetworkImageProvider(_url!)
      : FileImage(File(file!.path));

  Future<String> upload() async {
    if (_url case final url?) return url;
    final picked = file!;
    final extension = RegExp(r'\.[a-zA-Z0-9]{1,8}$')
            .firstMatch(picked.name)
            ?.group(0)
            ?.toLowerCase() ??
        '';
    final storage = FirebaseStorage.instance.ref().child(
          'tools_images/${DateTime.now().microsecondsSinceEpoch}$extension',
        );
    await storage
        .putFile(
          File(picked.path),
          SettableMetadata(contentType: picked.mimeType),
        )
        .timeout(const Duration(seconds: 90));
    final url =
        await storage.getDownloadURL().timeout(const Duration(seconds: 30));
    _url = url;
    return url;
  }
}

Future<List<String>> uploadProductPhotos(List<ProductPhoto> photos) async {
  final urls = <String>[];
  for (final photo in photos) {
    urls.add(await photo.upload());
  }
  return urls;
}

Map<String, dynamic> productImageFields(List<String> urls) => {
      'imagePath': urls.isEmpty ? '' : urls.first,
      'imageUrls': urls,
    };

class ProductPhotoPicker extends StatefulWidget {
  const ProductPhotoPicker({
    super.key,
    required this.photos,
    required this.onChanged,
    required this.onBusyChanged,
    required this.enabled,
  });

  final List<ProductPhoto> photos;
  final ValueChanged<List<ProductPhoto>> onChanged;
  final ValueChanged<bool> onBusyChanged;
  final bool enabled;

  @override
  State<ProductPhotoPicker> createState() => _ProductPhotoPickerState();
}

class _ProductPhotoPickerState extends State<ProductPhotoPicker> {
  static const _androidPhotoPicker =
      MethodChannel('appliances_store_app/product_photo_picker');
  final _picker = ImagePicker();
  bool _picking = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    final available = productPhotoLimit - widget.photos.length;
    if (_picking || !widget.enabled || available <= 0) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    widget.onBusyChanged(true);
    try {
      final files = await _selectPhotos(source, available);
      if (!mounted || files.isEmpty) return;
      final remaining = productPhotoLimit - widget.photos.length;
      if (files.length > remaining) {
        setState(() {
          _error = remaining == 0
              ? 'الحد الأقصى أربع صور.'
              : 'اختر $remaining أو أقل من الصور.';
        });
        return;
      }
      widget.onChanged([...widget.photos, ...files.map(ProductPhoto.fromFile)]);
    } on Exception {
      if (mounted) setState(() => _error = 'تعذّر اختيار الصور.');
    } finally {
      if (mounted) {
        setState(() => _picking = false);
        widget.onBusyChanged(false);
      }
    }
  }

  Future<List<XFile>> _selectPhotos(ImageSource source, int available) async {
    if (source == ImageSource.gallery && available > 1) {
      final platform = ImagePickerPlatform.instance;
      if (platform is ImagePickerAndroid) {
        if (await _androidSupportsSelectionLimit()) {
          final previous = platform.useAndroidPhotoPicker;
          platform.useAndroidPhotoPicker = true;
          try {
            return await _picker.pickMultiImage(limit: available);
          } finally {
            platform.useAndroidPhotoPicker = previous;
          }
        }
      } else if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android) {
        return _picker.pickMultiImage(limit: available);
      }
    }
    final picked = await _picker.pickImage(source: source);
    return picked == null ? [] : [picked];
  }

  Future<bool> _androidSupportsSelectionLimit() async {
    try {
      return await _androidPhotoPicker
              .invokeMethod<bool>('supportsSelectionLimit') ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final canEdit = widget.enabled && !_picking;
    final canAdd = canEdit && photos.length < productPhotoLimit;
    return Container(
      key: const ValueKey('product-photo-field'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFC),
        border: Border.all(color: const Color(0xFFC4D5DF)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('صور المنتج (${photos.length}/$productPhotoLimit)'),
          const SizedBox(height: 6),
          if (photos.isNotEmpty)
            LayoutBuilder(builder: (context, constraints) {
              final side = ((constraints.maxWidth - 18) / productPhotoLimit)
                  .clamp(38.0, 94.0);
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (index, photo) in photos.indexed)
                    SizedBox.square(
                      dimension: side,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: ColoredBox(
                              color: const Color(0xFFF2F7FA),
                              child: Image(
                                image: ResizeImage.resizeIfNeeded(
                                    240, null, photo.preview),
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          ),
                          if (canEdit)
                            PositionedDirectional(
                              top: 1,
                              end: 1,
                              child: Tooltip(
                                message: 'إزالة الصورة ${index + 1}',
                                child: Material(
                                  color: Colors.black54,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => widget.onChanged(
                                        [...photos]..removeAt(index)),
                                    child: const SizedBox.square(
                                      dimension: 24,
                                      child: Icon(Icons.close,
                                          size: 16, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            }),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: canAdd ? () => _pick(ImageSource.camera) : null,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('كاميرا'),
              ),
              OutlinedButton.icon(
                onPressed: canAdd ? () => _pick(ImageSource.gallery) : null,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('استوديو'),
              ),
            ],
          ),
          if (_error case final error?)
            Text(error, style: const TextStyle(color: Colors.red)),
        ],
      ),
    );
  }
}
