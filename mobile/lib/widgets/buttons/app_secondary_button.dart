import 'package:flutter/material.dart';

/// Secondary/outlined action - used for a screen's non-primary action
/// (e.g. "Cancel" next to a primary "Save").
class AppSecondaryButton extends StatelessWidget {
  const AppSecondaryButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(onPressed: onPressed, child: Text(label));
  }
}
