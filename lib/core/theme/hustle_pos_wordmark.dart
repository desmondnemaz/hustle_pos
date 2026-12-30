import 'package:flutter/material.dart';

/// Branded wordmark for HustlePOS with bold, high-contrast typography.
class HustlePosWordmark extends StatelessWidget {
  const HustlePosWordmark({
    super.key,
    this.fontSize = 26,
  });

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final baseStyle = Theme.of(context).textTheme.headlineMedium?.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          height: 1.1,
        );

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Hustle',
            style: baseStyle?.copyWith(color: colorScheme.onSurface),
          ),
          TextSpan(
            text: 'POS',
            style: baseStyle?.copyWith(color: colorScheme.primary),
          ),
        ],
      ),
    );
  }
}
