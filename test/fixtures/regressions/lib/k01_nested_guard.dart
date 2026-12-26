import 'package:flutter/material.dart';

Future<void> nested(BuildContext context, bool x) async {
  await load();
  if (x) {
    if (!mounted) return;
    Navigator.pop(context);
  }
  Navigator.pop(context); // expect: K01
}

Future<void> nestedBlock(BuildContext context, bool x) async {
  await load();
  if (x) {
    if (!mounted) {
      return;
    }
    Navigator.pop(context);
  }
  Navigator.pop(context); // expect: K01
}
