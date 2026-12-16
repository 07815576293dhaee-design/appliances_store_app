import 'package:flutter/material.dart';

class StockDepletedStrip extends StatelessWidget {
  const StockDepletedStrip({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: const Color(0xFFC62828),
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
        child: const Text(
          'نفدت الكمية',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
        ),
      );
}
