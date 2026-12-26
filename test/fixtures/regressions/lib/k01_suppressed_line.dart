import 'package:flutter/material.dart';

Future<void> suppressOne(BuildContext context, bool x) async {
  await load();
  // flutter-ultimate:ignore K01 checked by hand
  Navigator.pop(context);
  Navigator.pop(context); // expect: K01
}
