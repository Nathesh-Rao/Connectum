import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

/// The mark at the bottom right of my own bubble: a clock while waiting, a
/// tick when sent, two ticks when delivered, two accent ticks when read (direct
/// messages only; groups and the global room stop at the single tick) and an
/// error mark when it failed. A change fades and scales in place.
class MessageStatusMark extends StatelessWidget {
  const MessageStatusMark({
    super.key,
    required this.status,
    required this.isDirect,
    this.palette,
  });

  final MessageStatus status;
  final bool isDirect;

  /// When given, the ticks of my own bubble in this chat's tones: sent and
  /// delivered a light tone, read a bright accent tone, on the strong bubble.
  /// The shapes (one tick, two ticks, a clock) are the same and carry the
  /// meaning on their own.
  final ChatPalette? palette;

  /// What is drawn: only a direct message shows delivered and read; in a
  /// group, the global room, a host thread and My Work Space it stops at sent.
  static MessageStatus effectiveStatus(MessageStatus status, bool isDirect) =>
      isDirect ||
          (status != MessageStatus.delivered && status != MessageStatus.read)
      ? status
      : MessageStatus.sent;

  @override
  Widget build(BuildContext context) {
    final effective = effectiveStatus(status, isDirect);
    final p = palette;
    final quiet = p?.tickSent ?? AppColors.muted;
    final (icon, color, label) = switch (effective) {
      MessageStatus.pending ||
      MessageStatus.sending => (Icons.schedule, quiet, 'Sending'),
      MessageStatus.sent => (Icons.check, quiet, 'Sent'),
      MessageStatus.delivered => (Icons.done_all, quiet, 'Delivered'),
      MessageStatus.read => (
        Icons.done_all,
        p?.tickRead ?? AppColors.primaryBright,
        'Read',
      ),
      MessageStatus.failed => (
        Icons.error_outline,
        p?.tickFailed ?? AppColors.error,
        'Not sent',
      ),
    };
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: reduced ? Duration.zero : AppDurations.base,
        switchInCurve: AppCurves.out,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: Tween<double>(begin: 0.6, end: 1).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          icon,
          key: ValueKey(
            icon.codePoint * 10 + (effective == MessageStatus.read ? 1 : 0),
          ),
          size: AppSpacing.statusIcon,
          color: color,
        ),
      ),
    );
  }
}
