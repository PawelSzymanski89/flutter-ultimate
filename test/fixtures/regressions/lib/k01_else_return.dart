import 'package:flutter/material.dart';

Future<void> elseReturns(BuildContext context, bool x) async {
  if (x) {
    await load();
  } else {
    return;
  }
  Navigator.pop(context); // expect: K01
}

Future<void> elseReturnsMixed(BuildContext context, bool x) async {
  if (x) {
    await load();
  } else { return; }
  Navigator.pop(context); // expect: K01
}

Future<void> elseReturnsOneLine(BuildContext context, bool x) async {
  if (x) { await load(); } else { return; }
  Navigator.pop(context); // expect: K01
}
