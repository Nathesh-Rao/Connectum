import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'package:connectum/features/smart_view/smart_view_controller.dart';
import 'package:connectum/features/smart_view/smart_view_view.dart';
import 'package:connectum/features/smart_view/viewers/sv_viewers.dart';
import 'package:connectum/features/smart_view/widgets/sv_charts_sheet.dart';
import 'package:connectum/features/smart_view/widgets/sv_file_preview_dialog.dart';
import 'package:connectum/features/smart_view/widgets/sv_insight_sheet.dart';
import 'package:connectum/features/smart_view/widgets/sv_kpi_sheet.dart';
import 'package:connectum/features/smart_view/widgets/sv_record_sheet.dart';
import 'package:connectum/data/smart_view/sv_columns.dart';
import 'package:connectum/data/smart_view/sv_prefs.dart';
import 'package:connectum/data/smart_view/sv_query.dart';
import '../data/studio_env.dart';
import '../data/studio_files.dart';
import '../data/studio_smart_view.dart';
import '../studio_scope_binding.dart';
import '../widgets/studio_home.dart';

enum SmartViewMode {
  overview,
  table,
  drawer,
  search,
  views,
  fab,
  kpi,
  charts,
  record,
  fileXlsx,
  filePdf,
  fileImage,
  fileDocx,
  filePptx,
  fileZip,
  fileText,
  fileCsv,
}

/// The real Smart View tab on records answered from memory. [mode] picks the
/// frame: the cards or the table, the drawer, search, a saved view, the speed
/// dial, the KPI and Charts sheets, a record, or one of the file viewers.
class SmartViewScene extends StatelessWidget {
  const SmartViewScene({super.key, required this.mode});

  final SmartViewMode mode;

  static const _fileOf = {
    SmartViewMode.fileXlsx: StudioFiles.xlsxId,
    SmartViewMode.filePdf: StudioFiles.pdfId,
    SmartViewMode.fileImage: StudioFiles.imageId,
    SmartViewMode.fileDocx: StudioFiles.docxId,
    SmartViewMode.filePptx: StudioFiles.pptxId,
    SmartViewMode.fileZip: StudioFiles.zipId,
    SmartViewMode.fileText: StudioFiles.textId,
    SmartViewMode.fileCsv: StudioFiles.csvId,
  };

  bool get _isFile => _fileOf.containsKey(mode);

  SmartViewController _make() => StudioSmartRig.create(
    mode: mode == SmartViewMode.table || _isFile
        ? SvViewMode.table
        : SvViewMode.cards,
  ).controller;

  /// Reads the list, opens the structure and then sets the frame's own state.
  void _settle(SmartViewController c) => fireAndLog('studio', () async {
    await StudioSmartRig.open(
      c,
      _isFile ? StudioSmartData.inspection : StudioSmartData.purchase,
    );
    switch (mode) {
      case SmartViewMode.drawer:
        c.openDrawer();
      case SmartViewMode.search:
        c.isSearchOpen.value = true;
        c.searchField.text = 'harness';
        c.setQuery(const SmartViewQuery(search: 'harness'));
      case SmartViewMode.views:
        c.selectView('v-stage');
      default:
        break;
    }
  });

  @override
  Widget build(BuildContext context) => StudioScope<SmartViewController>(
    create: _make,
    afterPut: _settle,
    builder: (context, c) => StudioHome(
      tab: HomeTab.smartView,
      child: Stack(
        children: [
          Positioned.fill(
            child: SmartViewView(isDialOpen: mode == SmartViewMode.fab),
          ),
          if (mode == SmartViewMode.kpi)
            _Sheet(
              child: SvInsightSheetFrame(
                title: 'KPIs',
                icon: Icons.insights_outlined,
                tone: AppTones.primary,
                onClose: () {},
                body: SvKpiBody(controller: c),
              ),
            ),
          if (mode == SmartViewMode.charts)
            _Sheet(
              child: SvInsightSheetFrame(
                title: 'Charts',
                icon: Icons.bar_chart_rounded,
                tone: AppTones.violet,
                onClose: () {},
                body: SvChartsBody(controller: c),
              ),
            ),
          if (mode == SmartViewMode.record) _RecordSheet(controller: c),
          if (_isFile) _FilePreview(controller: c, fileId: _fileOf[mode]!),
        ],
      ),
    ),
  );
}

/// A sheet drawn in the frame over a scrim (a sheet route would be outside the
/// capture).
class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Stack(
      children: [
        const Positioned.fill(
          child: ColoredBox(color: AppColors.sheetBackdrop),
        ),
        Positioned.fill(child: child),
      ],
    ),
  );
}

class _RecordSheet extends StatelessWidget {
  const _RecordSheet({required this.controller});

  final SmartViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final rows = controller.shownRows;
    final source = controller.source;
    if (rows.isEmpty || source == null) return const SizedBox.shrink();
    return _Sheet(
      child: SvRecordSheetBody(
        data: SmartViewColumns.of(source).cardOf(rows.first),
      ),
    );
  });
}

/// The file viewer dialog, drawn in the frame over its scrim.
class _FilePreview extends StatelessWidget {
  const _FilePreview({required this.controller, required this.fileId});

  final SmartViewController controller;
  final String fileId;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: AppColors.ink.withValues(alpha: AppSv.fileScrim),
          ),
        ),
        Positioned.fill(
          child: SvFilePreviewHost(
            controller: controller.newFilePreview([
              StudioFiles.byId(fileId),
            ], 0),
            viewers: StudioEnv.isHeadless
                ? SvViewers(
                    pdf: (context, load, isActive) => const _PdfStandIn(),
                  )
                : const SvViewers(),
          ),
        ),
      ],
    ),
  );
}

/// Where a test draws the PDF page: the PDF engine is a native plugin that
/// only a device can load.
class _PdfStandIn extends StatelessWidget {
  const _PdfStandIn();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AppColors.fill,
    child: Center(child: Text('PDF page', style: AppText.caption)),
  );
}
