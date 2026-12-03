import 'package:flutter/widgets.dart';

import 'package:connectum/core/log/log.dart';

/// Runs [onShown] once, after the first frame of the step's card.
class TourShown extends StatefulWidget {
  const TourShown({super.key, required this.onShown, required this.child});

  final VoidCallback? onShown;
  final Widget child;

  @override
  State<TourShown> createState() => _TourShownState();
}

class _TourShownState extends State<TourShown> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final run = widget.onShown;
      if (mounted && run != null) safeSync('tour_shown', run);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
