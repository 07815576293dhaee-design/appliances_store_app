import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:convert';
import 'package:get/get.dart';
import '../controller/orders_controller.dart';
import '../views/shop_profile_screen.dart'; // تأكد أن مسار صفحة البروفايل صحيح لديك

class ShopAvatarWidget extends StatelessWidget {
  final OrdersController controller;

  const ShopAvatarWidget({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // إخفاء الصورة أثناء التحميل
      if (controller.isLoading.value) {
        return const SizedBox();
      }

      String imageString = controller.shopData['ownerImageUrl']?.toString() ?? 
                           controller.shopData['shopImageUrl']?.toString() ?? '';
      
      Widget avatarContent;
      if (imageString.isEmpty) {
        avatarContent = const Icon(Icons.person, color: Colors.grey, size: 25);
      } else if (imageString.trim().startsWith('http')) {
        avatarContent = CachedNetworkImage(
          imageUrl: imageString.trim(),
          fit: BoxFit.cover,
          placeholder: (context, url) => const Padding(
            padding: EdgeInsets.all(12.0),
            child: CircularProgressIndicator(color: Color(0xFF0083B0), strokeWidth: 2),
          ),
          errorWidget: (context, url, error) => const Icon(Icons.person, color: Colors.grey),
        );
      } else {
        try {
          String cleanBase64 = imageString.trim().replaceAll(RegExp(r'[^a-zA-Z0-9+/=]'), '');
          int pad = cleanBase64.length % 4;
          if (pad > 0) cleanBase64 += '=' * (4 - pad);
          avatarContent = Image.memory(base64Decode(cleanBase64), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.error, color: Colors.red));
        } catch (e) { 
          avatarContent = const Icon(Icons.error, color: Colors.red); 
        }
      }
      
      return GestureDetector(
      onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ShopProfileScreen(
                shopData: controller.shopData, 
              ),
            ),
          );
        },
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 50, height: 50, 
          decoration: BoxDecoration(
            shape: BoxShape.circle, 
            color: Colors.white,
            border: Border.all(color: Colors.white, width: 1.5), 
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))], 
          ), 
          clipBehavior: Clip.hardEdge, 
          child: avatarContent
        ),
      );
    });
  }
}