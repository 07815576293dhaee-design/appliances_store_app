import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

Future<int> prepareMarketOrders({
  required User merchant,
  required String mode,
  required List<String> orderIds,
  required List<String> selectedIds,
  required String itemName,
  String? offerId,
  required String batchId,
  bool picked = true,
  int? dueDay,
  int? unit,
  int? line,
}) async {
  final token = await merchant.getIdToken();
  if (token == null || FirebaseAuth.instance.currentUser?.uid != merchant.uid) {
    throw StateError('تعذّر التحقق من جلسة المحل.');
  }
  final project = FirebaseAuth.instance.app.options.projectId;
  final url = Uri.https(
      'us-central1-$project.cloudfunctions.net', '/prepareMarketOrders');
  final operationId = FirebaseFirestore.instance
      .collection('retail_preparation_operations')
      .doc()
      .id;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.postUrl(url);
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.write(jsonEncode({
      'data': {
        'operationId': operationId,
        'mode': unit == null ? mode : mode + '_unit',
        if (unit != null) 'unit': unit,
        if (line != null) 'line': line,
        'orderIds': orderIds,
        'selectedIds': selectedIds,
        'itemName': itemName,
        if (offerId != null) 'offerId': offerId,
        'batchId': batchId,
        'picked': picked,
        if (dueDay != null) 'dueDay': dueDay,
      }
    }));
    final response = await request.close().timeout(const Duration(seconds: 30));
    final payload = await response.transform(utf8.decoder).join();
    if (response.statusCode == HttpStatus.notFound) {
      throw StateError('دالة تجهيز الطلبات غير متوفرة على Firebase.');
    }
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(payload) as Map<String, dynamic>;
    } on FormatException {
      throw StateError('تعذّر الحصول على تأكيد التجهيز من Firebase.');
    }
    if (response.statusCode != 200 || body['error'] != null) {
      final error = body['error'];
      throw StateError(error is Map
          ? (error['message'] ?? 'تعذّر تجهيز الطلب.').toString()
          : 'تعذّر تجهيز الطلب.');
    }
    final result = body['result'] as Map<String, dynamic>;
    if (mode == 'cash' &&
        !result.containsKey('preparedItems') &&
        result['prepared'] == 0 &&
        result['updated'] is num &&
        (result['updated'] as num) > 0) {
      throw StateError(
        'تم تحديد القطعة فقط. حدّث دالة تجهيز الطلبات لتثبيت تجهيز القطعة.',
      );
    }
    final count = mode == 'cash_out_of_stock'
        ? result['unavailableItems']
        : result['preparedItems'] ?? result['prepared'];
    return (count as num).toInt();
  } finally {
    client.close(force: true);
  }
}
