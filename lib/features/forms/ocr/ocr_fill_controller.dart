import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../../data/ocr/ocr_documents.dart';
import '../widgets/location_texts.dart';
import 'ocr_form.dart';
import 'ocr_options.dart';
import 'ocr_review_controller.dart';
import 'ocr_scan_diagnostics.dart';

enum OcrStage { idle, picking, reading }

/// "Fill from a document" on one open form: picking, reading, and handing the
/// reading to a review.
class OcrFillController {
  OcrFillController({
    required this.repository,
    required this.documents,
    required this.connectivity,
    required this.form,
    this.optionsTimeout = const Duration(seconds: 4),
  });

  /// How long the lists of a scan are waited for.
  final Duration optionsTimeout;

  final OcrRepository repository;
  final OcrDocuments documents;
  final ConnectivityService connectivity;
  final OcrForm form;

  final stage = OcrStage.idle.obs;
  final error = RxnString();

  /// The error is a refused permission the settings can give.
  final canOpenSettings = false.obs;

  CancelToken? _cancel;
  int _run = 0;
  bool _isDisposed = false;

  bool get isShown =>
      stage.value != OcrStage.idle ||
      repository.isAvailable.value &&
          connectivity.state.value == AppConnectivity.online;

  void check() => fireAndLog('ocr', repository.refresh);

  /// Picks and reads a document. Null when there is nothing to review: backed
  /// out, cancelled, failed (see [error]) or one already under way.
  Future<OcrReviewController?> scan(OcrSource source) async {
    if (stage.value != OcrStage.idle || _isDisposed) return null;
    final run = ++_run;
    bool isStale() => _isDisposed || run != _run;
    error.value = null;
    canOpenSettings.value = false;
    stage.value = OcrStage.picking;
    try {
      final document = await documents.pick(source);
      if (document == null || isStale()) return null;
      stage.value = OcrStage.reading;
      final scope = repository.scope;
      final name = form.name();
      final cancel = _cancel = CancelToken();
      final (text, templates) = await (
        repository.read(document.bytes, document.mime, cancel: cancel),
        repository.templates(name),
      ).wait;
      if (isStale() || scope != repository.scope) return null;
      final fields = await form.fillable();
      if (isStale()) return null;
      final options = await loadOcrOptions(
        fields,
        form.optionsOf ?? (f) async => ocrOptionsOfDefinition(f),
        timeout: optionsTimeout,
      );
      if (isStale()) return null;
      return OcrReviewController.read(
        options: options,
        form: form,
        text: text,
        fields: fields,
        templates: templates,
        scope: scope,
        input: OcrScanInput(
          source: source.name,
          bytes: document.bytes.length,
          mime: document.mime,
        ),
      );
    } on OcrPickException catch (e) {
      if (isStale()) return null;
      canOpenSettings.value =
          e.problem == OcrPickProblem.cameraDenied ||
          e.problem == OcrPickProblem.photosDenied;
      error.value = OcrTexts.ofPick(e.problem);
    } on ParallelWaitError<Object?, (AsyncError?, AsyncError?)> catch (e) {
      if (!isStale()) _fail(e.errors.$1?.error);
    } catch (e) {
      // Only the kind: an error may quote what was read.
      AppLog.w('ocr', 'scan failed: ${e.runtimeType}');
      if (!isStale()) _fail(null);
    } finally {
      if (!isStale()) {
        _cancel = null;
        stage.value = OcrStage.idle;
      }
    }
    return null;
  }

  void _fail(Object? e) {
    if (e is OcrException) {
      if (e.problem != OcrProblem.cancelled) error.value = OcrTexts.of(e);
    } else {
      error.value = OcrTexts.unavailable;
    }
  }

  void cancel() {
    if (stage.value == OcrStage.idle) return;
    _run++;
    _cancel?.cancel();
    _cancel = null;
    stage.value = OcrStage.idle;
  }

  void dispose() {
    _isDisposed = true;
    _cancel?.cancel();
  }
}
