import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/notifications/notifications.dart';
import 'package:connectum/features/tickets/tickets.dart';
import '../models/api_message.dart';

/// One API message as a received bubble: its title, how it went, who it is
/// from, the words, the answer on request, and Mark resolved / Dismiss while
/// it is open.
class ApiMessageCard extends StatefulWidget {
  const ApiMessageCard({
    super.key,
    required this.item,
    required this.onResolve,
    required this.onDismiss,
  });

  final FeedItem item;
  final VoidCallback onResolve;
  final VoidCallback onDismiss;

  @override
  State<ApiMessageCard> createState() => _ApiMessageCardState();
}

class _ApiMessageCardState extends State<ApiMessageCard> {
  final _isOpen = ValueNotifier(false);

  @override
  void dispose() {
    _isOpen.dispose();
    super.dispose();
  }

  static AppTone _toneOf(FeedItem n) => ApiMessage.isResolved(n)
      ? AppTones.slate
      : switch (n.outcome) {
          'success' => AppTones.green,
          'error' => AppTones.red,
          _ => AppTones.blue,
        };

  @override
  Widget build(BuildContext context) {
    final n = widget.item;
    final p = ChatPalette.of(context);
    final answer = ApiMessage.answer(n);
    final source = n.source ?? '';
    final meta = AppText.caption.copyWith(color: p.metaFor(isMine: false));
    final body = AppText.readable.copyWith(color: p.textFor(isMine: false));
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.bubbleGap),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, box) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: ChatBubbleShell.maxWidthOf(box.maxWidth),
            ),
            child: ChatBubbleShell(
              isMine: false,
              hasTail: true,
              placement: BubbleFooterPlacement.below,
              footer: BubbleFooterSpec(timeLabel: ChatTime.time(n.ts)),
              contentBuilder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    n.title.isEmpty ? ConnectionTexts.apiDefaultTitle : n.title,
                    style: body.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  TicketPill(
                    label: ApiMessage.tag(n),
                    icon: Icons.api,
                    tone: _toneOf(n),
                  ),
                  if (source.isNotEmpty)
                    Text('${ConnectionTexts.apiFrom} $source', style: meta),
                  if (n.message.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(n.message, style: body),
                  ],
                  if (answer != null)
                    ValueListenableBuilder(
                      valueListenable: _isOpen,
                      builder: (context, isOpen, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppButton.text(
                            label: ConnectionTexts.apiResponse,
                            leadingIcon: isOpen
                                ? Icons.expand_less
                                : Icons.expand_more,
                            onPressed: () => _isOpen.value = !isOpen,
                          ),
                          if (isOpen) Text(answer, style: meta),
                        ],
                      ),
                    ),
                  if (!ApiMessage.isResolved(n))
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        AppButton.text(
                          label: ConnectionTexts.apiMarkResolved,
                          tone: AppTextButtonTone.accent,
                          leadingIcon: Icons.check_circle_outline,
                          onPressed: widget.onResolve,
                        ),
                        AppButton.text(
                          label: ConnectionTexts.apiDismiss,
                          leadingIcon: Icons.close,
                          onPressed: widget.onDismiss,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
