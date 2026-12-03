import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../../data/location/location_service.dart';
import 'location_texts.dart';

/// Why there is no position, with Retry or the settings page that fixes it.
class LocationProblem extends StatelessWidget {
  const LocationProblem({
    super.key,
    required this.status,
    required this.onRetry,
    required this.onSettings,
  });

  final LocationStatus status;
  final VoidCallback onRetry;
  final ValueChanged<LocationStatus> onSettings;

  @override
  Widget build(BuildContext context) {
    final opens = LocationTexts.opensSettings(status);
    return Row(
      children: [
        Expanded(child: AppFieldError(LocationTexts.problem(status))),
        const SizedBox(width: AppSpacing.xs),
        AppCircleIconButton(
          icon: opens ? Icons.settings_outlined : Icons.refresh,
          label: LocationTexts.action(status),
          onPressed: opens ? () => onSettings(status) : onRetry,
        ),
      ],
    );
  }
}
