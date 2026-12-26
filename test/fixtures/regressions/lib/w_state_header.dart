import 'package:flutter/material.dart';

class _S<T> extends State<F<T>> {
  final _c = TextEditingController(); // expect: W01

  @override
  Widget build(BuildContext context) => TextField(controller: _c);
}

class _WrappedState
    extends State<Wrapped> {
  final _t = Timer(d, f); // expect: W06

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _CaseState
    extends State<Case> {
  final scrollController = ScrollController();
  double last = 0;

  void remember() {
    last = scrollController.position.pixels;
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(controller: scrollController);
}
