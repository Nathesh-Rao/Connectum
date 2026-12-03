import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';

enum LocationWay { mine, map }

/// The small sheets of a location field.
class LocationSheets {
  LocationSheets._();

  /// Said before the system's own permission prompt. True to go on.
  static Future<bool> explain(BuildContext context) async {
    if (!context.mounted) return false;
    final isGoingOn = await AppBottomSheet.show<bool>(
      context,
      title: 'Use your location?',
      child: const LocationRationale(),
    );
    return isGoingOn ?? false;
  }

  /// How to pick another place.
  static Future<LocationWay?> change(BuildContext context) =>
      AppBottomSheet.show<LocationWay>(
        context,
        title: 'Change location',
        child: const _ChangeWays(),
      );
}

class LocationRationale extends StatelessWidget {
  const LocationRationale({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Connectum uses your location to fill location fields in forms. It is '
        'read only while you use the app, and sent only with the form.',
        style: AppText.body,
      ),
      const SizedBox(height: AppSpacing.md),
      AppButton.primary(
        label: 'Continue',
        isCentered: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
      const SizedBox(height: AppSpacing.xs),
      AppButton.text(
        label: 'Not now',
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}

class _ChangeWays extends StatelessWidget {
  const _ChangeWays();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppButton.secondary(
        label: 'Use my location',
        icon: Icons.my_location,
        onPressed: () => Navigator.of(context).pop(LocationWay.mine),
      ),
      const SizedBox(height: AppSpacing.xs),
      AppButton.secondary(
        label: 'Pick on map',
        icon: Icons.map_outlined,
        onPressed: () => Navigator.of(context).pop(LocationWay.map),
      ),
    ],
  );
}
