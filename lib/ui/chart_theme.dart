import 'package:flutter/material.dart';

import 'design/colors.dart';

/// The colour of a category in the current brightness; the palette has 12 slots.
Color categoryColor(BuildContext context, int colorIndex) {
  final palette = context.rasid.chart;
  return palette[colorIndex % palette.length];
}

const chartAnimation = Duration(milliseconds: 300);

/// Axis labels: `labelSmall` at 60% opacity.
TextStyle axisStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.labelSmall!.copyWith(
    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
  );
}
