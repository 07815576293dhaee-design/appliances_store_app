import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

String? internationalShopPhone(String phone) {
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    phone = phone
        .replaceAll(arabicDigits[i], '$i')
        .replaceAll(persianDigits[i], '$i');
  }
  final clean = phone.replaceAll(RegExp(r'[^\d]'), '');
  final national = clean.replaceFirst(RegExp(r'^(?:00964|964)(?=7)'), '0');
  return RegExp(r'^07[3-9]\d{8}$').hasMatch(national)
      ? '+964${national.substring(1)}'
      : null;
}

User? verifiedShopUser(String phone) {
  final user = FirebaseAuth.instance.currentUser;
  final international = internationalShopPhone(phone);
  return international != null && user?.phoneNumber == international
      ? user
      : null;
}

Future<User?> confirmShopPhone(BuildContext context, String phone) async {
  final verified = verifiedShopUser(phone);
  if (verified != null || !context.mounted) return verified;
  final international = internationalShopPhone(phone);
  if (international == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('رقم المحل المحفوظ غير صالح للتأكيد.')),
    );
    return null;
  }
  return showDialog<User>(
    context: context,
    builder: (_) =>
        _ShopVerificationDialog(phone: phone, international: international),
  );
}

class _ShopVerificationDialog extends StatefulWidget {
  const _ShopVerificationDialog(
      {required this.phone, required this.international});
  final String phone;
  final String international;

  @override
  State<_ShopVerificationDialog> createState() =>
      _ShopVerificationDialogState();
}

class _ShopVerificationDialogState extends State<_ShopVerificationDialog> {
  final _code = TextEditingController();
  String? _verificationId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _fail(String text) {
    if (mounted)
      setState(() {
        _busy = false;
        _error = text;
      });
  }

  Future<void> _signIn(PhoneAuthCredential credential) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithCredential(credential);
      if (!mounted) return;
      final user = verifiedShopUser(widget.phone);
      if (user == null) {
        _fail('الرقم المؤكّد يختلف عن رقم المحل.');
        return;
      }
      Navigator.pop(context, user);
    } catch (_) {
      _fail('تعذّر تأكيد الرمز. راجع رمز الرسالة وحاول مرة ثانية.');
    }
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: widget.international,
        verificationCompleted: _signIn,
        verificationFailed: (_) =>
            _fail('تعذّر إرسال رسالة التأكيد. حاول مرة ثانية.'),
        codeSent: (id, _) {
          if (mounted)
            setState(() {
              _verificationId = id;
              _busy = false;
            });
        },
        codeAutoRetrievalTimeout: (id) {
          if (mounted && _verificationId == null) {
            setState(() {
              _verificationId = id;
              _busy = false;
            });
          }
        },
      );
    } catch (_) {
      _fail('تعذّر إرسال رسالة التأكيد. حاول مرة ثانية.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _verificationId;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('تأكيد رقم المحل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.phone, textDirection: TextDirection.ltr),
            if (id != null)
              TextField(
                controller: _code,
                enabled: !_busy,
                maxLength: 6,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'رمز رسالة SMS'),
                onChanged: (_) => setState(() {}),
              ),
            if (_error case final error?)
              Text(error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: _busy || (id != null && _code.text.length != 6)
                ? null
                : id == null
                    ? _send
                    : () => _signIn(PhoneAuthProvider.credential(
                        verificationId: id, smsCode: _code.text)),
            child: Text(_busy
                ? 'جاري التحقق…'
                : id == null
                    ? 'إرسال رمز'
                    : 'تأكيد الرمز'),
          ),
        ],
      ),
    );
  }
}
