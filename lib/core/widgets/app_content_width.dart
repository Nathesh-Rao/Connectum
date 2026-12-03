import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// Centres [child] and keeps it at most [maxWidth] wide, so a screen made for
/// a phone does not stretch across a tablet. Narrower than [maxWidth] (every
/// phone) it changes nothing.
class AppContentWidth extends StatelessWidget {
  const AppContentWidth({
    super.key,
    required this.child,
    this.maxWidth = AppSpacing.contentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
