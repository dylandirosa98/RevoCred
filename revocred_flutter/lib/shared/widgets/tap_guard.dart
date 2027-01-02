import 'package:flutter/material.dart';

/// Ignores taps on [child] for a moment after it appears or [id] changes. The
/// second half of a double tap then cannot press what just moved under it.
class TapGuard extends StatelessWidget {
  const TapGuard({
    required this.id,
    required this.child,
    this.wait = const Duration(milliseconds: 400),
    super.key,
  });

  final Object id;
  final Duration wait;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(id),
    tween: Tween(begin: 0, end: 1),
    duration: wait,
    builder: (context, value, child) =>
        AbsorbPointer(absorbing: value < 1, child: child),
    child: child,
  );
}
