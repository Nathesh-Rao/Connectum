import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/forms/forms.dart';
import '../data/studio_places.dart';
import '../studio_scope_binding.dart';

/// The location field as a form draws it: empty, filled and read only.
class LocationFieldScene extends StatelessWidget {
  const LocationFieldScene({super.key});

  static Widget _labelled(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [FormFieldLabel(label), child],
    ),
  );

  @override
  Widget build(BuildContext context) {
    const maps = StudioMaps();
    void none() {}
    return Material(
      color: AppColors.white,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text('Site visit', style: AppText.subtitle),
            const SizedBox(height: AppSpacing.md),
            _labelled(
              'Where to meet',
              LocationCard(
                value: null,
                maps: maps,
                hasMap: true,
                onUseMine: none,
                onPickOnMap: none,
              ),
            ),
            _labelled(
              'Site',
              LocationCard(
                value: StudioPlaces.place.toValue(),
                maps: maps,
                hasMap: true,
                onChange: none,
                onClear: none,
                onCopy: (_) {},
                onOpenInMaps: (_) {},
              ),
            ),
            _labelled(
              'Where the form was opened',
              LocationCard(
                value: StudioPlaces.place.toValue(),
                maps: maps,
                hasMap: true,
                isLocked: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Pick on map" on a drawn map.
class LocationPickerScene extends StatelessWidget {
  const LocationPickerScene({super.key});

  @override
  Widget build(BuildContext context) => StudioScope<LocationPickerController>(
    create: () => LocationPickerController(
      places: StudioPlaces.make(),
      initial: StudioPlaces.place,
    ),
    builder: (context, c) => Material(
      color: AppColors.white,
      child: SafeArea(bottom: false, child: LocationPickerSheet(controller: c)),
    ),
  );
}
