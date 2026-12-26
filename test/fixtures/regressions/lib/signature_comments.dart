import 'package:flutter/material.dart';

Future<void> signedAwait(BuildContext context, bool x) async {
  // flutter-ultimate: K01 no await before this
  log('a'); // flutter-ultimate: K01 removed await load()
  Navigator.pop(context);
}

Future<void> signedGuard(BuildContext context, bool x) async {
  await load();
  // flutter-ultimate: K01 if (!mounted) return;
  log('a'); // flutter-ultimate: K01 if (!mounted) return;
  Navigator.pop(context); // expect: K01
}

class Signed extends StatefulWidget {
  const Signed({super.key});
  @override
  State<Signed> createState() => _SignedState();
}

class _SignedState extends State<Signed> {
  final _c = TextEditingController(); // expect: W01

  @override
  void dispose() {
    log('a'); // flutter-ultimate: W01 _c.dispose() was here
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(controller: _c);
}
