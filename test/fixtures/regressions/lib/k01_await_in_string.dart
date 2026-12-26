import 'package:flutter/material.dart';

Future<void> awaitInString(BuildContext context, bool x) async {
  log('please await the result');
  log("it's an await here");
  Navigator.pop(context);
}
