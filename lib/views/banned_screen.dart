import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

class BannedScreen extends StatelessWidget {
  final String reason;
  final DateTime? banUntil;

  const BannedScreen({super.key, required this.reason, this.banUntil});

  @override
  Widget build(BuildContext context) {
    String formattedDate = banUntil != null 
        ? DateFormat('yyyy/MM/dd - hh:mm a').format(banUntil!)
        : 'غير محدد';

    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block, size: 80, color: Colors.red),
              const SizedBox(height: 20),
              const Text(
                "تم حظر حسابك",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.red),
              ),
              const SizedBox(height: 15),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Column(
                  children: [
                    const Text("سبب الحظر:", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 16)),
                    const SizedBox(height: 5),
                    Text(reason, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.black87)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text("سيتم رفع الحظر تلقائياً بتاريخ:", style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.bold)),
              Text(formattedDate, style: const TextStyle(fontSize: 16, color: Colors.black87, fontWeight: FontWeight.bold), textDirection: TextDirection.ltr),
            ],
          ),
        ),
      ),
    );
  }
}