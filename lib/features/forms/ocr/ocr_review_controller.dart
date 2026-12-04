import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'document_mapper.dart';
import 'ocr_fields.dart';
import '../widgets/location_texts.dart';
import 'ocr_form.dart';
import 'ocr_options.dart';
import 'ocr_scan_diagnostics.dart';

/// Why the review came out as it did.
enum OcrOutcome { remembered, automatic, nothing }

/// What stands under one row of the review.
class OcrRow {
  const OcrRow({
    required this.field,
    this.picked,
    this.value,
    this.error,
    this.isGuess = false,
    this.replaces,
    this.note,
    this.shownAs,
    this.diagnostics,
    this.hint,
  });

  /// Why a field with nothing chosen was left empty, when there is a reason.
  final String? note;

  /// A helper line under a field with nothing chosen.
  final String? hint;

  /// The words of a list choice, when they differ from what is stored.
  final String? shownAs;

  /// Codes and counts about a field that is not being filled; never a value.
  final String? diagnostics;

  final FormFieldDef field;

  /// The chosen piece, null for "Leave empty".
  final int? picked;
  final Object? value;
  final String? error;
  final bool isGuess;

  /// What the form holds now, when the chosen value differs.
  final String? replaces;

  bool get isFilling => picked != null && error == null;
}

/// One reading under review. Nothing is written to the form until [apply]; the
/// text lives only as long as this object.
class OcrReviewController {
  OcrReviewController._({
    required this.form,
    required this.fields,
    required this.pieces,
    required this.fingerprint,
    required this.template,
    required this.templates,
    required this.rowCount,
    required this.input,
    required this.outcome,
    required this.scope,
    required Map<String, int> picks,
    required Map<String, ({int piece, bool sure})> guesses,
    required Map<String, OcrOptions> options,
    required Map<String, DocField> docs,
    required Map<String, DocField> autoDocs,
    required Set<String> autoFound,
    required Map<String, ({bool? isLocated, String? reason})> recalls,
  }) : _guesses = guesses,
       _options = options,
       _docs = docs,
       _autoDocs = autoDocs,
       _autoFound = autoFound,
       _recalls = recalls {
    this.picks.assignAll(picks);
    // A reason is not left folded away.
    isOthersOpen.value =
        picks.isEmpty ||
        fields.any((f) => !picks.containsKey(f.name) && _noteOf(f) != null);
    _unfilledAtScan = [
      for (var i = 0; i < fields.length; i++)
        if (!picks.containsKey(fields[i].name)) i,
    ];
    if (!kReleaseMode) {
      for (final line in scanDiagnostics) {
        AppLog.i('ocr', line);
      }
      for (final f in fields) {
        if (f.type != 'list') continue;
        AppLog.i('ocr', 'list ${diagnosticsOf(f)}');
      }
    }
  }

  /// The web's order: the automatic match, then the mapping remembered for
  /// this kind of document, which replaces a guess only where its piece gives
  /// a value the field takes.
  factory OcrReviewController.read({
    required OcrForm form,
    required String text,
    required List<FormFieldDef> fields,
    required List<DocTemplate> templates,
    String scope = '',
    Map<String, OcrOptions> options = const {},
    OcrScanInput? input,
  }) {
    final docs = {
      for (final f in fields) f.name: docFieldOf(f, options[f.name]),
    };
    final autoDocs = {
      for (final f in fields) f.name: automaticFieldOf(f, options[f.name]),
    };
    final mapping = mapDocumentToFields(text, autoDocs.values.toList());
    final found = piecesOf(text);
    final fingerprint = fingerprintOf(found);
    final pieces = [...found];
    final picks = <String, int>{};
    final guesses = <String, ({int piece, bool sure})>{};
    for (final m in mapping.matches) {
      var at = pieces.indexWhere((p) => p.text == m.found);
      if (at < 0) {
        pieces.add(DocPiece(text: m.found, kind: 'cell'));
        at = pieces.length - 1;
      }
      picks[m.name] = at;
      guesses[m.name] = (piece: at, sure: m.sure);
    }
    final template = bestTemplate(templates, fingerprint);
    final recalls = <String, ({bool? isLocated, String? reason})>{};
    var isRemembered = false;
    if (template != null) {
      for (final f in fields) {
        final name = f.name;
        final locator = template.map[name];
        if (locator == null) continue;
        // As on the web: among the matched texts too.
        final at = locate(pieces, locator);
        if (at < 0) {
          recalls[name] = (isLocated: false, reason: OcrTexts.rememberedGone);
          continue;
        }
        final error = valueFor(docs[name]!, pieces[at].text).error;
        if (error != null) {
          recalls[name] = (isLocated: true, reason: error);
          continue;
        }
        if (isUnreadable(f, pieces[at].text)) {
          recalls[name] = (isLocated: true, reason: OcrTexts.unreadableText);
          continue;
        }
        recalls[name] = (isLocated: true, reason: null);
        picks[name] = at;
        guesses.remove(name);
        isRemembered = true;
      }
    }
    return OcrReviewController._(
      form: form,
      fields: fields,
      pieces: pieces,
      fingerprint: fingerprint,
      template: template,
      templates: templates,
      rowCount: rowsOf(text).length,
      input: input,
      outcome: isRemembered
          ? OcrOutcome.remembered
          : picks.isNotEmpty
          ? OcrOutcome.automatic
          : OcrOutcome.nothing,
      scope: scope,
      picks: picks,
      guesses: guesses,
      options: options,
      docs: docs,
      autoDocs: autoDocs,
      autoFound: {for (final m in mapping.matches) m.name},
      recalls: recalls,
    );
  }

  /// The choices of this scan's lists.
  final Map<String, OcrOptions> _options;

  /// Each field with those choices, as read, chosen and applied.
  final Map<String, DocField> _docs;

  /// Each field as the automatic match read it.
  final Map<String, DocField> _autoDocs;
  final Set<String> _autoFound;

  /// Text the reader could not read: a remembered mapping never points at it.
  static bool isUnreadable(FormFieldDef f, String text) =>
      f.type == 'text' && looksGarbled(text);

  /// The value of a chosen piece: a match left as it was found is read as the
  /// web reads it, the person's own choice with the shown words too.
  DocChoice _valueOf(String name, int at) => valueFor(
    _guesses[name]?.piece == at ? _autoDocs[name]! : _docs[name]!,
    pieces[at].text,
  );

  /// What became of the remembered mapping, per field it names.
  final Map<String, ({bool? isLocated, String? reason})> _recalls;

  OcrOptionsState? _stateOf(FormFieldDef f) => _options[f.name]?.state;

  /// A waiting list is nothing to report: its parent is still empty.
  String? _noteOf(FormFieldDef f) => switch (_stateOf(f)) {
    OcrOptionsState.waiting => null,
    OcrOptionsState.failed => OcrTexts.optionsNotLoaded,
    _ => _recalls[f.name]?.reason,
  };

  /// Codes and counts about one field, for the debug line and the log.
  String diagnosticsOf(FormFieldDef f) {
    final recall = _recalls[f.name];
    final located = switch (recall?.isLocated) {
      true => 'yes',
      false => 'no',
      null => template == null ? 'no_mapping' : 'not_in_mapping',
    };
    final at = picks[f.name];
    final value = at == null ? null : _valueOf(f.name, at);
    final String code;
    if (_stateOf(f) == OcrOptionsState.failed) {
      code = 'options_failed';
    } else if (_stateOf(f) == OcrOptionsState.waiting) {
      code = 'options_waiting';
    } else if (at != null) {
      code = value!.error == null ? 'ok' : 'no_match';
    } else if (recall?.reason == OcrTexts.unreadableText) {
      code = 'unreadable';
    } else if (recall?.reason != null) {
      code = recall!.isLocated! ? 'no_match' : 'not_found';
    } else {
      code = 'not_tried';
    }
    final count = (_docs[f.name]?['options'] as List?)?.length ?? 0;
    final list = f.type == 'list'
        ? ' options=$count source=${ocrSourceKind(f)}'
        : '';
    final auto = _autoFound.contains(f.name) ? 'found' : 'none';
    final named = template?.map.containsKey(f.name) == true
        ? 'named'
        : 'not_named';
    final outcome = value == null
        ? 'none'
        : value.error == null
        ? 'ok'
        : 'error';
    return 'f${fields.indexOf(f) + 1} type=${f.type} auto=$auto '
        'template=$named located=$located code=$code$list value=$outcome';
  }

  /// The block at the top of a debug review.
  List<String> get scanDiagnostics => [
    ...ocrScanLines(
      input: input,
      rows: rowCount,
      pieces: pieces,
      fingerprint: fingerprint,
      templates: templates,
      chosen: template,
      fields: [for (final f in fields) _docs[f.name]!],
      unfilled: _unfilledAtScan,
    ),
    saveDiagnostics,
  ];

  String get saveDiagnostics => ocrSaveLine(
    templates: templates,
    chosen: template,
    fingerprint: fingerprint,
    filling: {
      for (final f in fields)
        if (picks[f.name] case final int at
            when _valueOf(f.name, at).error == null &&
                !isUnreadable(f, pieces[at].text))
          f.name: pieces[at],
    },
  );

  late final List<int> _unfilledAtScan;

  final OcrForm form;

  /// The fields that could be filled when the document was read.
  final List<FormFieldDef> fields;
  final List<DocPiece> pieces;
  final List<int> fingerprint;
  final DocTemplate? template;

  /// The remembered mappings as the server listed them.
  final List<DocTemplate> templates;
  final int rowCount;
  final OcrScanInput? input;
  final OcrOutcome outcome;

  /// Whose form and mappings these are.
  final String scope;

  final Map<String, ({int piece, bool sure})> _guesses;
  final picks = <String, int>{}.obs;
  final isOthersOpen = false.obs;
  final isDiagnosticsOpen = false.obs;
  final isApplying = false.obs;

  void choose(String name, int? piece) {
    if (piece == null || piece < 0 || piece >= pieces.length) {
      picks.remove(name);
    } else {
      picks[name] = piece;
    }
  }

  OcrRow rowOf(FormFieldDef f) {
    final at = picks[f.name];
    if (at == null) {
      final note = _noteOf(f);
      return OcrRow(
        field: f,
        note: note,
        hint:
            note == null &&
                outcome == OcrOutcome.remembered &&
                template?.map.containsKey(f.name) == false
            ? OcrTexts.notRemembered
            : null,
        diagnostics: diagnosticsOf(f),
      );
    }
    final doc = _docs[f.name]!;
    final choice = _valueOf(f.name, at);
    final line = f.type == 'list' ? diagnosticsOf(f) : null;
    if (choice.error != null) {
      return OcrRow(
        field: f,
        picked: at,
        error: _stateOf(f) == OcrOptionsState.failed
            ? OcrTexts.optionsNotLoaded
            : choice.error,
        diagnostics: diagnosticsOf(f),
      );
    }
    final guess = _guesses[f.name];
    final isSure = guess != null && guess.piece == at
        ? guess.sure
        : choice.sure;
    final current = form.valueOf(f.name);
    final isHeld = current != null && current != '';
    final was = isHeld ? form.show(f, current) : '';
    return OcrRow(
      field: f,
      picked: at,
      diagnostics: line,
      shownAs: _labelsOf(doc, choice.value),
      value: choice.value,
      isGuess: !isSure,
      replaces: was.isNotEmpty && was != form.show(f, choice.value!)
          ? was
          : null,
    );
  }

  /// The shown words of a list value, when they differ from what is stored.
  static String? _labelsOf(DocField doc, Object? value) {
    final labels = doc['optionLabels'];
    if (doc['type'] != 'list' || labels is! Map || value == null) return null;
    final values = value is List ? value : [value];
    final shown = [for (final v in values) idText(labels[v] ?? v)];
    return shown.join(', ') == values.join(', ') ? null : shown.join(', ');
  }

  List<OcrRow> get rows => [for (final f in fields) rowOf(f)];

  int get fillCount => rows.where((r) => r.isFilling).length;

  /// Puts the chosen values into the form, dropping what can no longer be
  /// typed into, then remembers where they sat. How many were filled.
  Future<int> apply() async {
    if (isApplying.value || fillCount == 0) return 0;
    isApplying.value = true;
    try {
      final typable = {for (final f in await form.fillable()) f.name: f};
      final values = <String, Object>{};
      final chosen = <String, DocPiece>{};
      for (final f in fields) {
        final now = typable[f.name];
        final at = picks[f.name];
        if (now == null || at == null) continue;
        final choice = _valueOf(f.name, at);
        final value = choice.value;
        if (choice.error != null || value == null) continue;
        values[f.name] = value;
        // Filled if the person wants it, never remembered.
        if (!isUnreadable(f, pieces[at].text)) chosen[f.name] = pieces[at];
      }
      if (values.isEmpty) return 0;
      if (!kReleaseMode) {
        AppLog.i(
          'ocr',
          ocrSaveLine(
            templates: templates,
            chosen: template,
            fingerprint: fingerprint,
            filling: chosen,
          ),
        );
      }
      form.apply(values);
      form.remember(scope, templateFrom(template, fingerprint, chosen));
      return values.length;
    } catch (e) {
      // Only the kind: an error may quote a value.
      AppLog.w('ocr', 'apply failed: ${e.runtimeType}');
      return 0;
    } finally {
      isApplying.value = false;
    }
  }
}
