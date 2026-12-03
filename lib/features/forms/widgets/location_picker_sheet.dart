import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../form_field_icons.dart';
import '../location_picker_controller.dart';
import 'form_field_shell.dart';
import 'location_problem.dart';
import 'location_sheets.dart';
import 'location_texts.dart';

/// "Pick on map", full height: search at the top, the map under a fixed pin,
/// the address of the pin and Confirm at the bottom.
class LocationPickerSheet extends StatelessWidget {
  const LocationPickerSheet({super.key, required this.controller});

  static const title = 'Location';
  static const searchHint = 'Search an address';
  static const clearSearch = 'Clear search';
  static const satelliteView = 'Satellite view';
  static const mapView = 'Map view';
  static const locateMe = 'Locate me';

  final LocationPickerController controller;

  /// The confirmed place, or null when the sheet was closed. The sheet owns
  /// [controller] from here on.
  static Future<GeoPlace?> show(
    BuildContext context,
    LocationPickerController controller,
  ) {
    controller.onInit();
    return AppBottomSheet.showFull<GeoPlace>(
      context,
      onDispose: controller.onClose,
      child: LocationPickerSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              AppSpacing.xs,
              AppSpacing.md,
              0,
            ),
            child: Row(
              children: [
                AppButton.icon(
                  icon: Icons.close,
                  semanticLabel: 'Close the map',
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: const Text(
                      LocationPickerSheet.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xxs,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: _SearchField(controller: controller),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _MapArea(controller: controller)),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: box.maxHeight * AppSpacing.mapPanelMaxFraction,
                    ),
                    child: SingleChildScrollView(
                      child: _Panel(controller: controller),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller});

  static const _search = FormFieldIcon(Icons.search, AppTones.blue);

  final LocationPickerController controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.searchText,
    builder: (context, value, _) => AppTextField(
      controller: controller.searchText,
      hint: LocationPickerSheet.searchHint,
      tile: const FormIconTile(_search),
      borderRadius: AppRadius.cardAll,
      horizontalPadding: AppSpacing.formPaddingX,
      focusBorderColor: AppColors.primaryBright,
      activeBorderWidth: AppSpacing.formActiveBorder,
      textInputAction: TextInputAction.search,
      onChanged: controller.onQuery,
      suffix: value.text.isEmpty
          ? null
          : AppCircleIconButton(
              icon: Icons.close,
              label: LocationPickerSheet.clearSearch,
              tone: AppTones.slate,
              onPressed: () {
                controller.searchText.clear();
                controller.onQuery('');
              },
            ),
    ),
  );
}

class _MapArea extends StatelessWidget {
  const _MapArea({required this.controller});

  final LocationPickerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Obx(
            () => switch (c.isMapAvailable.value) {
              null => const ColoredBox(color: AppColors.fill),
              false => const _NoMap(),
              true => Stack(
                fit: StackFit.expand,
                children: [
                  c.places.maps.picker(c.mapSpec),
                  _CentrePin(controller: c),
                ],
              ),
            },
          ),
          PositionedDirectional(
            end: AppSpacing.sm,
            bottom: AppSpacing.sm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                Obx(
                  () => c.isMapAvailable.value != true
                      ? const SizedBox.shrink()
                      : ValueListenableBuilder<bool>(
                          valueListenable: c.isSatellite,
                          builder: (context, isOn, _) => AppCircleIconButton(
                            icon: isOn
                                ? Icons.map_outlined
                                : Icons.satellite_alt_outlined,
                            label: isOn
                                ? LocationPickerSheet.mapView
                                : LocationPickerSheet.satelliteView,
                            isFloating: true,
                            onPressed: () => c.isSatellite.value = !isOn,
                          ),
                        ),
                ),
                Obx(
                  () => AppCircleIconButton(
                    icon: Icons.my_location,
                    label: LocationPickerSheet.locateMe,
                    isFloating: true,
                    isBusy: c.isLocating.value,
                    onPressed: () => c.locate(
                      explain: () => LocationSheets.explain(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: AppSpacing.sm,
            right: AppSpacing.sm,
            top: 0,
            bottom: 0,
            child: Align(
              alignment: Alignment.topCenter,
              child: Obx(() => _results(context)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context) {
    final c = controller;
    final found = c.results.toList();
    final message = c.isSearching.value
        ? 'Searching...'
        : c.searchMessage.value;
    if (found.isEmpty && message == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppRadius.mdAll,
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: AppRadius.mdAll,
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Text(
                    message,
                    style: AppText.caption.copyWith(color: AppColors.muted),
                  ),
                ),
              for (final suggestion in found)
                _Result(
                  suggestion: suggestion,
                  onTap: () =>
                      fireAndLog('location_picker', () => c.select(suggestion)),
                ),
              if (found.any((s) => s.isFromGoogle))
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Text(
                    'Google Maps',
                    textAlign: TextAlign.end,
                    style: AppText.caption.copyWith(color: AppColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pin stays in the middle: it lifts while the map moves and settles
/// when it stops. Its tip marks the point.
class _CentrePin extends StatelessWidget {
  const _CentrePin({required this.controller});

  final LocationPickerController controller;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Obx(() {
      final isUp = controller.isMoving.value;
      return Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: AppSpacing.mapPinShadow,
            height: AppSpacing.mapPinShadow / 2,
            decoration: const BoxDecoration(
              color: AppColors.sheetBackdrop,
              borderRadius: AppRadius.pillAll,
            ),
          ),
          AnimatedPadding(
            duration: AppDurations.fast,
            curve: AppCurves.out,
            padding: EdgeInsets.only(
              bottom:
                  AppSpacing.mapPin + (isUp ? AppSpacing.mapPinLift * 2 : 0),
            ),
            child: const Icon(
              Icons.location_pin,
              size: AppSpacing.mapPin,
              color: AppColors.primary,
            ),
          ),
        ],
      );
    }),
  );
}

class _Result extends StatelessWidget {
  const _Result({required this.suggestion, required this.onTap});

  static const _pin = FormFieldIcon(Icons.place_outlined, AppTones.red);

  final PlaceSuggestion suggestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.controlHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.formPaddingX,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            const FormIconTile(_pin),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    suggestion.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.input,
                  ),
                  if (suggestion.detail.isNotEmpty)
                    Text(
                      suggestion.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(color: AppColors.muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NoMap extends StatelessWidget {
  const _NoMap();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.fill,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.map_outlined,
              size: AppSpacing.mapStateIcon,
              color: AppColors.muted,
            ),
            Text(
              LocationTexts.noMap,
              textAlign: TextAlign.center,
              style: AppText.bodyStrong,
            ),
            Text(
              'Search for an address, or use the locate button.',
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.controller});

  static const _pin = FormFieldIcon(Icons.place_outlined, AppTones.red);

  final LocationPickerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Obx(() {
        final place = c.point.value;
        final problem = c.problem.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormFieldShell(
              tile: const FormIconTile(_pin),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    place == null
                        ? 'Move the map, search, or use the locate button.'
                        : place.shown,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.input.copyWith(
                      color: place == null ? AppColors.muted : AppColors.ink,
                    ),
                  ),
                  if (c.isLookingUp.value)
                    Text(
                      'Looking up the address...',
                      style: AppText.caption.copyWith(color: AppColors.muted),
                    ),
                ],
              ),
            ),
            if (problem != null)
              LocationProblem(
                status: problem,
                onRetry: () =>
                    c.locate(explain: () => LocationSheets.explain(context)),
                onSettings: c.places.locations.openSettingsFor,
              ),
            const SizedBox(height: AppSpacing.sm),
            AppButton.primary(
              label: 'Confirm',
              icon: Icons.check,
              isCentered: true,
              onPressed: place == null
                  ? null
                  : () => Navigator.of(context).pop(c.point.value),
            ),
          ],
        );
      }),
    );
  }
}
