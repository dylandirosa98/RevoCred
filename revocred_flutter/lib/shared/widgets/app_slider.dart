import 'package:flutter/material.dart';

/// A [Slider] that iPhones can read aloud.
///
/// Flutter's slider draws its value bubble through the screen's overlay. On
/// iOS that can empty the accessibility tree of the whole screen, so VoiceOver
/// finds nothing at all (flutter/flutter#190357, fixed after 3.44). An overlay
/// of its own keeps the slider and its bubble together. Never put this inside
/// a MergeSemantics, which brings the problem back; test/ios_semantics_test.dart
/// checks the screens that use it.
class AppSlider extends StatelessWidget {
  const AppSlider({
    required this.value,
    required this.max,
    required this.divisions,
    required this.label,
    required this.semanticFormatterCallback,
    required this.onChanged,
    super.key,
    this.min = 0,
  });

  final double value;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final SemanticFormatterCallback semanticFormatterCallback;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Overlay.wrap(
    alwaysSizeToContent: true,
    clipBehavior: Clip.none,
    child: Slider(
      value: value,
      min: min,
      max: max,
      divisions: divisions,
      label: label,
      semanticFormatterCallback: semanticFormatterCallback,
      onChanged: onChanged,
    ),
  );
}
