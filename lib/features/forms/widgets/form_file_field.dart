import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../form_controller.dart';
import '../form_field_icons.dart';
import '../form_rules.dart';
import '../models/field_input.dart';
import 'form_field_shell.dart';

/// The files of a file field: each is uploaded as soon as it is chosen, and
/// the record keeps the ids. One file, or up to ten when the field takes
/// several.
class FormFileField extends StatelessWidget {
  const FormFileField({
    super.key,
    required this.controller,
    required this.input,
  });

  final FormController controller;
  final FieldInput input;

  static const _limitNote = 'Up to 10 MB each';

  @override
  Widget build(BuildContext context) {
    final f = input.def;
    final max = FormRules.maxFiles(f);
    return Obx(() {
      final items = input.files.toList();
      final canAdd = f.isMulti ? items.length < max : true;
      final addLabel = items.isEmpty
          ? 'Attach a file'
          : f.isMulti
          ? 'Attach another file'
          : 'Replace file';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormFieldShell(
            tile: FormIconTile(FormFieldIcons.of(f)),
            error: input.error,
            semanticLabel: f.caption,
            onTap: canAdd ? () => _choose(context) : null,
            trailing: [
              if (canAdd)
                AppCircleIconButton(
                  icon: !f.isMulti && items.isNotEmpty
                      ? Icons.swap_horiz
                      : Icons.add,
                  label: addLabel,
                  onPressed: () => _choose(context),
                ),
            ],
            below: items.isEmpty
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xxs),
                          child: _FileChip(
                            item: item,
                            onRetry: () => controller.retryFile(input, item),
                            onRemove: () => controller.removeFile(input, item),
                          ),
                        ),
                    ],
                  ),
            child: Text(
              items.isEmpty
                  ? 'Attach a file'
                  : items.length == 1
                  ? '1 file'
                  : '${items.length} files',
              style: AppText.input.copyWith(
                color: items.isEmpty ? AppColors.muted : AppColors.ink,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(_limitNote, style: AppText.caption),
          ),
        ],
      );
    });
  }

  void _choose(BuildContext context) {
    AppBottomSheet.show<void>(
      context,
      title: 'Attach a file',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _option(
            context,
            Icons.photo_camera_outlined,
            'Take a photo',
            AttachSource.camera,
          ),
          _option(
            context,
            Icons.photo_library_outlined,
            'Choose a photo',
            AttachSource.library,
          ),
          _option(
            context,
            Icons.description_outlined,
            'Choose a document',
            AttachSource.document,
          ),
        ],
      ),
    );
  }

  Widget _option(
    BuildContext context,
    IconData icon,
    String title,
    AttachSource source,
  ) => AppListRow(
    title: title,
    leading: Icon(icon, color: AppColors.ink),
    onTap: () {
      Navigator.of(context).pop();
      controller.addFile(input, source);
    },
  );
}

class _FileChip extends StatelessWidget {
  const _FileChip({
    required this.item,
    required this.onRetry,
    required this.onRemove,
  });

  final FormFileItem item;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  static String _size(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final state = item.state.value;
    final error = item.error.value;
    final size = _size(item.size);
    final isFailed = state == FormFileState.failed;
    return Container(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: AppRadius.controlAll,
        border: Border.all(color: isFailed ? AppColors.error : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.readable.copyWith(color: AppColors.ink),
                    ),
                    if (size.isNotEmpty) Text(size, style: AppText.caption),
                  ],
                ),
              ),
              if (isFailed)
                AppCircleIconButton(
                  icon: Icons.refresh,
                  label: 'Retry',
                  onPressed: onRetry,
                ),
              AppCircleIconButton(
                icon: Icons.close,
                label: 'Remove file',
                tone: AppTones.slate,
                onPressed: onRemove,
              ),
            ],
          ),
          if (state == FormFileState.uploading)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                end: AppSpacing.sm,
                bottom: AppSpacing.xs,
              ),
              child: AppProgressBar(value: item.progress.value),
            ),
          if (isFailed && error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppFieldError(error),
            ),
        ],
      ),
    );
  });
}
