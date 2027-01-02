import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The client's mockups (Points Simulator, Credit Card Cheat Sheet) use a bolder
/// violet, a white page and plain grey cards. Scoped to those screens so the
/// rest of the app keeps its palette. Under this theme `subtle` is the lavender fill and `raised` the grey one.
ThemeData mockupTheme(ThemeData base) {
  final dark = base.brightness == Brightness.dark;
  final app = base.extension<ProductTheme>()!;
  final product = dark
      ? app.copyWith(
          action: const Color(0xFFA476FF),
          subtle: const Color(0xFF2B2042),
          raised: const Color(0xFF211E29),
        )
      : app.copyWith(
          canvas: Colors.white,
          action: const Color(0xFF6F35DB),
          subtle: const Color(0xFFF3EDFF),
          raised: const Color(0xFFF4F4F7),
          border: const Color(0xFFE4E4EB),
        );
  return base.copyWith(
    extensions: [product],
    colorScheme: base.colorScheme.copyWith(primary: product.action),
    // Unstyled text is body copy in muted grey elsewhere; here it is the
    // mockup's near-black titles, airport codes and prices.
    textTheme: base.textTheme.copyWith(
      bodyMedium: base.textTheme.bodyMedium?.copyWith(color: product.ink),
    ),
    scaffoldBackgroundColor: product.canvas,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: product.canvas,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: product.border)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: product.action),
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: product.action,
      inactiveTrackColor: product.border,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      thumbColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 16),
      thumbShape: const RoundSliderThumbShape(elevation: 3),
      overlayColor: product.action.withValues(alpha: .12),
      valueIndicatorColor: product.action,
    ),
  );
}

/// "RevoCred" in the app bar, as in the client's mockups.
class RevoCredWordmark extends StatelessWidget {
  const RevoCredWordmark({super.key});

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: 'Revo',
      children: [
        TextSpan(
          text: 'Cred',
          style: TextStyle(color: context.product.action),
        ),
      ],
    ),
    style: const TextStyle(
      fontSize: 23,
      fontWeight: FontWeight.w800,
      letterSpacing: -.9,
    ),
  );
}
