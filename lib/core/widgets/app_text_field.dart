import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:connectum/core/theme/theme.dart';
import 'app_field_error.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.minLines = 1,
    this.maxLines = 1,
    this.maxLength,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.autofillHints,
    this.textAlign = TextAlign.start,
    this.horizontalPadding = AppSpacing.controlPaddingX,
    this.readOnly = false,
    this.onTap,
    this.suffix,
    this.leading,
    this.textStyle = AppText.input,
    this.minHeight = AppSpacing.controlHeight,
    this.borderColor = AppColors.inputBorder,
    this.borderRadius = AppRadius.controlAll,
    this.helperText,
    this.fillColor = AppColors.white,
    this.hasFocusRing = true,
    this.focusBorderColor,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.tile,
    this.activeBorderWidth = 1,
    this.hasErrorIcon = false,
    this.semanticLabel,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextAlign textAlign;
  final double horizontalPadding;
  final bool readOnly;
  final VoidCallback? onTap;
  final Widget? suffix;
  final Widget? leading;
  final TextStyle textStyle;
  final double minHeight;
  final Color borderColor;
  final BorderRadius borderRadius;
  final String? helperText;
  final Color fillColor;

  /// False when the field sits inside a container that shows the focus.
  final bool hasFocusRing;

  /// A softer focus: this border on focus and no glow.
  final Color? focusBorderColor;

  final TextCapitalization textCapitalization;
  final bool autocorrect;

  /// A picture at the start of the box, beside the text: centred in a single
  /// line, at the top of a taller one.
  final Widget? tile;

  /// The border on focus and on error. The box keeps its size either way.
  final double activeBorderWidth;

  /// The error is shown with a small error icon before it.
  final bool hasErrorIcon;

  /// The field's name for a screen reader.
  final String? semanticLabel;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  double get _lineHeight =>
      widget.textStyle.fontSize! * widget.textStyle.height!;
  double get _borderExtent => widget.activeBorderWidth * 2;
  double get _singleLinePadding =>
      (widget.minHeight - _borderExtent - _lineHeight) / 2;

  bool _isFocused = false;

  bool get _hasError =>
      widget.errorText != null && widget.errorText!.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final borderColor = _hasError
        ? AppColors.error
        : _isFocused && widget.hasFocusRing
        ? (widget.focusBorderColor ?? AppColors.primaryBright)
        : widget.borderColor;
    final borderWidth = _hasError || _isFocused && widget.hasFocusRing
        ? widget.activeBorderWidth
        : 1.0;
    final field = _textField();
    final tile = widget.tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(widget.label!, style: AppText.fieldLabel),
          const SizedBox(height: AppSpacing.xs),
        ],
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (value) => setState(() => _isFocused = value),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppCurves.out,
            constraints: BoxConstraints(minHeight: widget.minHeight),
            decoration: BoxDecoration(
              color: widget.fillColor,
              borderRadius: widget.borderRadius,
              border: Border.all(color: borderColor, width: borderWidth),
              boxShadow:
                  _isFocused &&
                      widget.hasFocusRing &&
                      !_hasError &&
                      widget.focusBorderColor == null
                  ? AppShadows.focusRing
                  : null,
            ),
            padding: EdgeInsets.all(widget.activeBorderWidth - borderWidth),
            child: _named(
              tile == null
                  ? field
                  : Row(
                      crossAxisAlignment: widget.maxLines > 1
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            left: widget.horizontalPadding,
                            right: AppSpacing.xs,
                            top: widget.maxLines > 1
                                ? (widget.minHeight -
                                          _borderExtent -
                                          AppSpacing.formTile) /
                                      2
                                : 0,
                          ),
                          child: tile,
                        ),
                        Expanded(child: field),
                      ],
                    ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppDurations.fast,
          curve: AppCurves.out,
          alignment: Alignment.topLeft,
          child: _hasError
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: widget.hasErrorIcon
                      ? AppFieldError(widget.errorText!)
                      : Text(widget.errorText!, style: AppText.error),
                )
              : (widget.helperText == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(widget.helperText!, style: AppText.caption),
                      )),
        ),
      ],
    );
  }

  Widget _named(Widget child) => widget.semanticLabel == null
      ? child
      : Semantics(label: widget.semanticLabel, child: child);

  Widget _textField() => TextField(
    controller: widget.controller,
    focusNode: widget.focusNode,
    enabled: widget.enabled,
    autofocus: widget.autofocus,
    obscureText: widget.obscureText,
    keyboardType: widget.keyboardType,
    textInputAction: widget.textInputAction,
    textCapitalization: widget.textCapitalization,
    autocorrect: widget.autocorrect,
    enableSuggestions: widget.autocorrect,
    inputFormatters: widget.inputFormatters,
    autofillHints: widget.autofillHints,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    minLines: widget.minLines,
    maxLines: widget.maxLines,
    maxLength: widget.maxLength,
    textAlign: widget.textAlign,
    readOnly: widget.readOnly,
    onTap: widget.onTap,
    textAlignVertical: TextAlignVertical.center,
    style: widget.textStyle,
    strutStyle: StrutStyle(
      fontFamily: AppText.fontFamily,
      fontSize: widget.textStyle.fontSize,
      height: widget.textStyle.height,
      forceStrutHeight: true,
    ),
    cursorColor: AppColors.primaryBright,
    decoration: InputDecoration(
      isDense: true,
      filled: false,
      counterText: '',
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      hintText: widget.hint,
      hintStyle: widget.textStyle.copyWith(
        color: AppColors.muted.withAlpha(120),
        fontWeight: FontWeight.w500,
      ),
      suffixIcon: widget.suffix,
      // A suffix must not push the field past its own height.
      suffixIconConstraints: BoxConstraints(
        maxHeight: widget.minHeight - _borderExtent,
      ),
      prefixIcon: widget.leading == null
          ? null
          : Padding(
              padding: EdgeInsets.only(
                left: widget.horizontalPadding,
                right: AppSpacing.sm,
              ),
              child: widget.leading,
            ),
      prefixIconConstraints: const BoxConstraints(),
      contentPadding: EdgeInsets.only(
        left: widget.leading == null && widget.tile == null
            ? widget.horizontalPadding
            : 0,
        right: widget.leading == null ? widget.horizontalPadding : 0,
        top: _singleLinePadding,
        bottom: _singleLinePadding,
      ),
    ),
  );
}
