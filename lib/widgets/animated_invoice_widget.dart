import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AnimatedInvoiceWidget extends StatelessWidget {
  final int currentDues;
  final int creditLimit;

  const AnimatedInvoiceWidget({
    super.key, 
    required this.currentDues, 
    required this.creditLimit
  });

  @override
  Widget build(BuildContext context) {
    bool isLimitExceeded = currentDues >= creditLimit;
    String formattedDues = NumberFormat('#,###').format(currentDues);
    
    // الألوان تتغير تلقائياً إذا تجاوزت الديون الحد الائتماني
    Color mainColor = isLimitExceeded ? Colors.red : const Color(0xFF0083B0);
    Color bgColor = isLimitExceeded ? Colors.red.shade50 : Colors.white;

    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(15),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5, offset: Offset(0, 2))],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10), 
            decoration: BoxDecoration(
              color: mainColor.withOpacity(0.1), 
              shape: BoxShape.circle
            ), 
            child: Icon(
              isLimitExceeded ? Icons.warning_amber_rounded : Icons.receipt_long, 
              color: mainColor, 
              size: 28
            )
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "إجمالي الديون (الفاتورة)", 
                  style: TextStyle(
                    fontSize: 13, 
                    color: isLimitExceeded ? Colors.red.shade700 : Colors.grey, 
                    fontWeight: FontWeight.bold
                  )
                ),
                const SizedBox(height: 4),
               Text(
                  "$formattedDues دينار", 
                  style: TextStyle(
                    fontSize: 16, 
                    fontWeight: FontWeight.bold, 
                    color: isLimitExceeded ? Colors.red : Colors.black87
                  ) 
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}