import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../../widgets/location_texts.dart';
import '../document_mapper.dart';

/// A searchable list of "Leave empty" and every piece of the document's text,
/// shown as plain text. Only the rows on screen are built.
class OcrPieceChooser extends StatefulWidget {
  const OcrPieceChooser({
    super.key,
    required this.title,
    required this.pieces,
    this.selected,
  });

  /// What [show] answers for "Leave empty".
  static const empty = -1;

  final String title;
  final List<DocPiece> pieces;
  final int? selected;

  /// The chosen piece's index, [empty], or null when closed.
  static Future<int?> show(
    BuildContext context, {
    required String title,
    required List<DocPiece> pieces,
    int? selected,
  }) => AppBottomSheet.showPinned<int>(
    context,
    child: OcrPieceChooser(title: title, pieces: pieces, selected: selected),
  );

  @override
  State<OcrPieceChooser> createState() => _OcrPieceChooserState();
}

class _OcrPieceChooserState extends State<OcrPieceChooser> {
  final _search = TextEditingController();
  late final List<String> _lower = [
    for (final p in widget.pieces) p.text.toLowerCase(),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sheetPaddingX,
          AppSpacing.sm,
          AppSpacing.sheetPaddingX,
          AppSpacing.xs,
        ),
        child: Text(
          OcrTexts.chooseFor(widget.title),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.bodyStrong,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sheetPaddingX,
        ),
        child: AppSearchField(
          hint: OcrTexts.searchText,
          controller: _search,
          onChanged: (_) {},
        ),
      ),
      Flexible(
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _search,
          builder: (context, value, _) => _list(value.text.trim()),
        ),
      ),
    ],
  );

  Widget _list(String typed) {
    final query = typed.toLowerCase();
    final shown = [
      for (var i = 0; i < _lower.length; i++)
        if (query.isEmpty || _lower[i].contains(query)) i,
    ];
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sheetPaddingX,
        AppSpacing.xs,
        AppSpacing.sheetPaddingX,
        AppSpacing.sm + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: shown.length + 1 + (shown.isEmpty ? 1 : 0),
      itemBuilder: (context, row) {
        if (row == 0) {
          return _choice(
            OcrTexts.leaveEmpty,
            OcrPieceChooser.empty,
            isSelected: widget.selected == null,
            isQuiet: true,
          );
        }
        if (shown.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(OcrTexts.noText, style: AppText.caption),
          );
        }
        final i = shown[row - 1];
        return _choice(
          OcrTexts.clip(widget.pieces[i].text),
          i,
          isSelected: widget.selected == i,
        );
      },
    );
  }

  Widget _choice(
    String text,
    int answer, {
    required bool isSelected,
    bool isQuiet = false,
  }) => Semantics(
    button: true,
    selected: isSelected,
    child: Material(
      color: isSelected ? AppColors.primarySoft : AppColors.white,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(answer),
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.sm,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: AppText.readable.copyWith(
                    color: isQuiet ? AppColors.muted : AppColors.ink,
                  ),
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check,
                  size: AppSpacing.formTileIcon,
                  color: AppColors.primary,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
