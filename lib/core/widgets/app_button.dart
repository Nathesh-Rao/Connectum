import 'package:flutter/gestures.dart';
import './app_spinner.dart';
import './app_bubble_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'package:connectum/core/theme/theme.dart';

enum _AppButtonKind { primary, secondary, text, icon, toned, neutral }

enum AppTextButtonTone { muted, accent, ink }

class AppButton extends StatefulWidget {
  const AppButton.primary({
    super.key,
    required String this.label,
    required this.onPressed,
    this.icon,
    this.leadingIcon,
    this.isLoading = false,
    this.isCentered = false,
    this.isCompact = false,
    this.loadingLabel,
  }) : _kind = _AppButtonKind.primary,
       isDanger = false,
       tone = AppTextButtonTone.muted,
       color = null,
       toneColor = null,
       semanticLabel = null;

  const AppButton.secondary({
    super.key,
    required String this.label,
    required this.onPressed,
    this.icon,
    this.leadingIcon,
    this.isDanger = false,
    this.isLoading = false,
  }) : _kind = _AppButtonKind.secondary,
       tone = AppTextButtonTone.muted,
       color = null,
       toneColor = null,
       isCentered = true,
       isCompact = false,
       loadingLabel = null,
       semanticLabel = null;

  const AppButton.text({
    super.key,
    required String this.label,
    required this.onPressed,
    this.tone = AppTextButtonTone.muted,
    this.color,
    this.leadingIcon,
    this.isLoading = false,
  }) : _kind = _AppButtonKind.text,
       isDanger = false,
       icon = null,
       toneColor = null,
       isCentered = true,
       isCompact = false,
       loadingLabel = null,
       semanticLabel = null;

  const AppButton.icon({
    super.key,
    required IconData this.icon,
    required this.onPressed,
    required String this.semanticLabel,
  }) : _kind = _AppButtonKind.icon,
       isDanger = false,
       tone = AppTextButtonTone.muted,
       color = null,
       toneColor = null,
       label = null,
       leadingIcon = null,
       isCentered = true,
       isCompact = false,
       isLoading = false,
       loadingLabel = null;

  /// A main action in the colour of [toneColor] (white label): the approval
  /// answers. Disabled is a faded [toneColor]; loading keeps it, with a white
  /// ring.
  const AppButton.toned({
    super.key,
    required String this.label,
    required AppTone this.toneColor,
    required this.onPressed,
    this.isLoading = false,
  }) : _kind = _AppButtonKind.toned,
       isDanger = false,
       tone = AppTextButtonTone.muted,
       color = null,
       icon = null,
       leadingIcon = null,
       isCentered = true,
       isCompact = false,
       loadingLabel = null,
       semanticLabel = null;

  /// A quiet outlined button for the "other" choice next to a main action
  /// (Cancel): neutral ink and border, never the primary or a tone.
  const AppButton.neutral({
    super.key,
    required String this.label,
    required this.onPressed,
    this.semanticLabel,
  }) : _kind = _AppButtonKind.neutral,
       isDanger = false,
       tone = AppTextButtonTone.muted,
       color = null,
       toneColor = null,
       icon = null,
       leadingIcon = null,
       isCentered = true,
       isCompact = false,
       isLoading = false,
       loadingLabel = null;

  final _AppButtonKind _kind;
  final String? label;
  final String? semanticLabel;
  final IconData? icon;
  final IconData? leadingIcon;
  final AppTextButtonTone tone;

  /// Text only: replaces the colour of [tone].
  final Color? color;

  /// Toned only: the colour family of the button.
  final AppTone? toneColor;

  /// Secondary only: the label, icon and border use the error colour.
  final bool isDanger;

  /// Primary buttons put the label on the left and the icon on the right
  /// (the prototype); sheets centre them.
  final bool isCentered;
  final bool isCompact;
  final VoidCallback? onPressed;
  final bool isLoading;

  /// Primary only: shown next to the spinner while loading.
  final String? loadingLabel;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> with TickerProviderStateMixin {
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: AppDurations.spin,
  );

  Offset? _pressOrigin;
  bool _isPressed = false;
  bool _isFocused = false;

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  void _press(PointerDownEvent event) {
    if (!_isEnabled) return;
    _pressOrigin = event.position;
    _setPressed(true);
    _springTo(AppDistances.pressScale);
  }

  void _move(PointerMoveEvent event) {
    final origin = _pressOrigin;
    if (origin != null && (event.position - origin).distance > kTouchSlop) {
      _release();
    }
  }

  void _release([PointerEvent? _]) {
    if (_pressOrigin == null) return;
    _pressOrigin = null;
    _setPressed(false);
    _springTo(1);
  }

  void _setPressed(bool value) {
    if (!mounted || _isPressed == value) return;
    setState(() => _isPressed = value);
  }

  void _springTo(double target) {
    if (!mounted) return;
    _scale.animateWith(
      SpringSimulation(
        AppCurves.pressSpring,
        _scale.value,
        target,
        _scale.velocity,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.isLoading && widget._kind == _AppButtonKind.text) _spin.repeat();
  }

  @override
  void didUpdateWidget(AppButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._kind != _AppButtonKind.text) return;
    if (widget.isLoading && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.isLoading && _spin.isAnimating) {
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = switch (widget._kind) {
      _AppButtonKind.icon => _buildIcon(),
      _AppButtonKind.text => _buildText(),
      _AppButtonKind.toned || _AppButtonKind.neutral => _buildBlock(),
      _ => _buildLabelled(),
    };
    return Semantics(
      button: true,
      enabled: _isEnabled,
      label: widget._kind == _AppButtonKind.neutral
          ? null
          : widget.semanticLabel,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _press,
        onPointerMove: _move,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _isEnabled ? widget.onPressed : null,
          child: AnimatedBuilder(
            animation: _scale,
            builder: (_, child) =>
                Transform.scale(scale: _scale.value, child: child),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildText() {
    final color =
        widget.color ??
        switch (widget.tone) {
          AppTextButtonTone.accent => AppColors.primaryStrong,
          AppTextButtonTone.ink => AppColors.ink,
          AppTextButtonTone.muted => AppColors.muted,
        };
    final isDimmed = !_isEnabled && !widget.isLoading;
    final tint = isDimmed ? AppColors.slateLight : color;
    final label = Text(
      widget.label!,
      style: AppText.action.copyWith(color: tint),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: AppSpacing.minTapTarget,
        minWidth: AppSpacing.minTapTarget,
      ),
      child: Center(
        widthFactor: 1,
        child: widget.leadingIcon == null
            ? label
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RotationTransition(
                      turns: _spin,
                      child: Icon(widget.leadingIcon, size: 18, color: tint),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(child: label),
                  ],
                ),
              ),
      ),
    );
  }

  /// The toned and neutral buttons: the same height and corner radius, full
  /// width where the parent gives it.
  Widget _buildBlock() {
    final label = widget.label!;
    if (widget._kind == _AppButtonKind.neutral) {
      final field = Focus(
        onFocusChange: (v) {
          if (mounted) setState(() => _isFocused = v);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.controlHeight,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _isPressed ? AppColors.fill : AppColors.white,
              borderRadius: AppRadius.controlAll,
              border: Border.all(
                color: _isFocused
                    ? AppColors.ink
                    : _isPressed
                    ? AppColors.muted
                    : AppColors.inputBorder,
                width: _isFocused ? 2 : 1,
              ),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.buttonPaddingX,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.button.copyWith(
                    color: _isEnabled ? AppColors.ink : AppColors.disabledInk,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return Tooltip(
        message: widget.semanticLabel ?? label,
        excludeFromSemantics: true,
        child: field,
      );
    }
    final tone = widget.toneColor!;
    final fill = widget.isLoading || _isEnabled
        ? (_isPressed ? tone.strong : tone.solidOnWhite)
        : Color.alphaBlend(
            tone.solidOnWhite.withValues(
              alpha: AppDistances.tonedDisabledOpacity,
            ),
            AppColors.white,
          );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.controlHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: AppRadius.controlAll,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.buttonPaddingX,
            ),
            child: widget.isLoading
                ? const AppSpinner(
                    size: AppSpinnerSize.sm,
                    color: AppColors.white,
                  )
                : Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.button.copyWith(color: AppColors.white),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildIcon() {
    return SizedBox(
      width: AppSpacing.iconButton,
      height: AppSpacing.iconButton,
      child: Icon(
        widget.icon,
        size: 22,
        color: _isEnabled ? AppColors.ink : AppColors.muted,
      ),
    );
  }

  Widget _buildLabelled() {
    final isPrimary = widget._kind == _AppButtonKind.primary;
    final foreground = isPrimary
        ? AppColors.white
        : widget.isDanger
        ? AppColors.error
        : AppColors.ink;
    final background = AppColors.white;
    final hasIcons = widget.icon != null || widget.leadingIcon != null;
    final isSpaced = !widget.isCentered && hasIcons;
    final label = Text(
      widget.label!,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (widget.isCompact ? AppText.buttonSmall : AppText.button).copyWith(
        color: foreground,
      ),
    );
    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isCompact
            ? AppSpacing.compactButtonPaddingX
            : AppSpacing.buttonPaddingX,
      ),
      child: Center(
        child: widget.isLoading && widget.loadingLabel != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppSpinner(
                    size: AppSpinnerSize.sm,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      widget.loadingLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.button.copyWith(color: foreground),
                    ),
                  ),
                ],
              )
            : widget.isLoading
            ? AppSpinner(
                size: AppSpinnerSize.sm,
                color: isPrimary ? AppColors.white : AppColors.primary,
              )
            : Row(
                mainAxisSize: isSpaced ? MainAxisSize.max : MainAxisSize.min,
                children: [
                  if (widget.leadingIcon != null) ...[
                    Icon(widget.leadingIcon, size: 18, color: foreground),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  isSpaced ? Expanded(child: label) : Flexible(child: label),
                  if (widget.icon != null) ...[
                    if (!isSpaced) const SizedBox(width: AppSpacing.sm),
                    Icon(widget.icon, size: 18, color: foreground),
                  ],
                ],
              ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: widget.isCompact
            ? AppSpacing.compactButtonHeight
            : AppSpacing.controlHeight,
      ),
      child: isPrimary
          ? AppBubbleSurface(
              borderRadius: AppRadius.controlAll,
              isEnabled: _isEnabled || widget.isLoading,
              isPressed: _isPressed,
              child: content,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                borderRadius: AppRadius.controlAll,
                border: Border.all(
                  color: widget.isDanger
                      ? AppColors.error
                      : AppColors.inputBorder,
                ),
              ),
              child: content,
            ),
    );
  }
}
