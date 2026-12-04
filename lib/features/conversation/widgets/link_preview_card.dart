import 'package:flutter/material.dart';

import '../../../core/routes/message_link_route.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

/// The preview of a link, inside its message's bubble: title, description and
/// host. A tap opens the address in the phone's browser. The web also shows the
/// picture; the app fetches nothing from other hosts.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({
    super.key,
    required this.preview,
    required this.isMine,
    this.launcher = const LinkLauncher(),
  });

  final LinkPreview preview;
  final bool isMine;
  final LinkLauncher launcher;

  @override
  Widget build(BuildContext context) {
    final p = ChatPalette.of(context);
    final title = preview.title.isEmpty ? preview.url : preview.title;
    final meta = AppText.caption.copyWith(color: p.metaFor(isMine: isMine));
    final open = preview.canOpen
        ? () => fireAndLog('link_preview', () async {
            // A link to a message of this server opens in the app.
            if (MessageLinkRoute.tryOpen(preview.url)) return;
            await launcher.openExternal(preview.url);
          })
        : null;
    return Semantics(
      link: open != null,
      label: '${ConnectionTexts.linkPreview}: $title',
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Container(
          margin: const EdgeInsets.only(top: AppSpacing.xs),
          padding: const EdgeInsets.all(AppSpacing.xs),
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          decoration: BoxDecoration(
            border: Border.all(color: p.metaFor(isMine: isMine)),
            borderRadius: AppRadius.controlAll,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.readableStrong.copyWith(
                  color: p.textFor(isMine: isMine),
                ),
              ),
              if (preview.description.isNotEmpty)
                Text(
                  preview.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
              if (preview.host.isNotEmpty)
                Text(
                  preview.host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
