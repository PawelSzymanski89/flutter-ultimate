import 'package:flutter/material.dart';

Future<void> otherName(BuildContext context, bool x) async {
  final ctx = context;
  await load();
  if (!ctx.mounted) return;
  Navigator.pop(context);
}

Future<void> otherNamePositive(BuildContext context, bool x) async {
  final ctx = context;
  await load();
  if (ctx.mounted) {
    Navigator.pop(context);
  }
}
