import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../../data/location/location_service.dart';
import '../form_field_icons.dart';
import 'form_field_shell.dart';
import 'location_problem.dart';
import 'location_texts.dart';

/// A location field as drawn: the field box with a pin tile, empty with its
/// two ways to pick, or filled with the address, a still map inside the box and
/// what can be done with it. It holds nothing.
class LocationCard extends StatelessWidget {
  const LocationCard({
    super.key,
    required this.value,
    required this.maps,
    required this.hasMap,
    this.isLocked = false,
    this.isBusy = false,
    this.canClear = true,
    this.canCapture = true,
    this.hasError = false,
    this.problem,
    this.note,
    this.caption,
    this.onUseMine,
    this.onPickOnMap,
    this.onChange,
    this.onClear,
    this.onOpenInMaps,
    this.onCopy,
    this.onSettings,
  });

  static const placeholder = 'Set location';
  static const emptyText = 'No location yet';
  static const useMine = 'Use my location';
  static const pickOnMap = 'Pick on map';
  static const change = 'Change location';
  static const openInMaps = 'Open in Maps';
  static const clear = 'Clear location';
  static const copyHint = 'Long press to copy the coordinates';

  static const _pin = FormFieldIcon(Icons.place_outlined, AppTones.red);

  /// The held value, whatever its shape.
  final Object? value;
  final MapKit maps;

  /// Null while the key is being asked about.
  final bool? hasMap;
  final bool isLocked;
  final bool isBusy;
  final bool canClear;

  /// A locked field the form fills with "here" still offers to be filled
  /// while it is empty.
  final bool canCapture;
  final bool hasError;
  final LocationStatus? problem;
  final String? note;

  /// The field's name, for a screen reader.
  final String? caption;
  final VoidCallback? onUseMine;
  final VoidCallback? onPickOnMap;
  final VoidCallback? onChange;
  final VoidCallback? onClear;
  final ValueChanged<GeoPlace>? onOpenInMaps;
  final ValueChanged<GeoPlace>? onCopy;
  final ValueChanged<LocationStatus>? onSettings;

  @override
  Widget build(BuildContext context) {
    final place = GeoPlace.tryParse(value);
    final raw = place == null ? FormEntry.display(value) : '';
    final isEmpty = place == null && raw.isEmpty;
    final status = problem;
    final hint = note;
    final isOpenToFill = !isLocked || canCapture;
    final actions = isEmpty ? _emptyActions() : _filledActions(place);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final shell = FormFieldShell(
              tile: FormIconTile(_pin, isReadOnly: isLocked),
              isReadOnly: isLocked,
              hasError: hasError,
              semanticLabel: caption,
              actionsBelow:
                  actions.length > 1 &&
                  box.maxWidth < AppSpacing.locationActionsBelow,
              trailing: actions,
              below: place == null
                  ? null
                  : ClipRRect(
                      borderRadius: AppRadius.cardAll,
                      child: _preview(place),
                    ),
              child: Text(
                place != null
                    ? place.shown
                    : raw.isNotEmpty
                    ? raw
                    : isOpenToFill && !isLocked
                    ? placeholder
                    : emptyText,
                style: AppText.input.copyWith(
                  color: isEmpty
                      ? AppColors.muted
                      : isLocked
                      ? AppColors.readOnlyInk
                      : AppColors.ink,
                ),
              ),
            );
            if (place == null) return shell;
            return Semantics(
              container: true,
              hint: copyHint,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: onCopy == null ? null : () => onCopy!(place),
                child: shell,
              ),
            );
          },
        ),
        if (hint != null && place != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              hint,
              style: AppText.caption.copyWith(color: AppColors.muted),
            ),
          ),
        if (status != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: LocationProblem(
              status: status,
              onRetry: () => onUseMine?.call(),
              onSettings: (s) => onSettings?.call(s),
            ),
          ),
      ],
    );
  }

  List<Widget> _emptyActions() => [
    if (!isLocked || canCapture)
      AppCircleIconButton(
        icon: Icons.my_location,
        label: useMine,
        isBusy: isBusy,
        onPressed: onUseMine,
      ),
    if (!isLocked)
      AppCircleIconButton(
        icon: Icons.map_outlined,
        label: pickOnMap,
        onPressed: isBusy ? null : onPickOnMap,
      ),
  ];

  List<Widget> _filledActions(GeoPlace? place) => [
    if (!isLocked) ...[
      AppCircleIconButton(
        icon: Icons.edit_outlined,
        label: change,
        isBusy: isBusy,
        onPressed: onChange,
      ),
      if (place != null)
        AppCircleIconButton(
          icon: Icons.open_in_new,
          label: openInMaps,
          onPressed: onOpenInMaps == null ? null : () => onOpenInMaps!(place),
        ),
      if (canClear)
        AppCircleIconButton(
          icon: Icons.close,
          label: clear,
          tone: AppTones.slate,
          onPressed: onClear,
        ),
    ],
  ];

  Widget _preview(GeoPlace place) {
    if (hasMap == true) {
      return SizedBox(
        height: AppSpacing.mapPreviewHeight,
        child: maps.preview(place),
      );
    }
    return Container(
      constraints: const BoxConstraints(
        minHeight: AppSpacing.mapPreviewHeight / 2,
      ),
      color: AppColors.surfaceSubtle,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: hasMap == null
          ? const SizedBox.shrink()
          : Column(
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
                  style: AppText.caption.copyWith(color: AppColors.muted),
                ),
              ],
            ),
    );
  }
}
