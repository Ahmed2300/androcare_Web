import 'package:flutter/material.dart';

class ClinicalLtrScope extends StatelessWidget {
  const ClinicalLtrScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: child,
    );
  }
}
