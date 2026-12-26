import 'package:flutter/material.dart';

Future<void> orMounted(BuildContext context, bool x) async {
  await load();
  if (x || mounted) {
    Navigator.pop(context); // expect: K01
  }
}

Future<void> andMounted(BuildContext context, bool x) async {
  await load();
  if (x && mounted) {
    Navigator.pop(context);
  }
}

Future<void> notMountedAndX(BuildContext context, bool x) async {
  await load();
  if (!mounted && x) return;
  Navigator.pop(context); // expect: K01
}

Future<void> notMountedOrX(BuildContext context, bool x) async {
  await load();
  if (!mounted || x) return;
  Navigator.pop(context);
}
