import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, listEquals, mapEquals;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:dio/dio.dart';

import '../../core/debug/seed_ui.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../data/form_logic/form_logic_service.dart';
import '../../data/form_logic/form_logic_values.dart';
import '../../data/form_logic/sample_forms.dart';
import '../../data/location/location_service.dart';
import '../../data/ocr/ocr_documents.dart';
import '../../data/records/record_size.dart';
import '../../core/routes/app_routes.dart';
import '../../data/session_store.dart';
import 'form_rules.dart';
import 'location_picker_controller.dart';
import 'models/field_input.dart';
import 'models/form_chat_rule.dart';
import 'models/form_launch.dart';
import 'models/form_places.dart';
import 'ocr/ocr_fields.dart';
import 'ocr/ocr_fill_controller.dart';
import 'ocr/ocr_form.dart';
import 'ocr/ocr_options.dart';
import 'widgets/location_texts.dart';
import '../tickets/tickets_texts.dart';

/// One line of the banner: a refused field and where it is on screen (null
/// when the form does not draw it).
class FormProblem {
  const FormProblem(this.text, this.target);

  final String text;
  final GlobalKey? target;
}

/// One open form: the answers, the checks and the send. It lives under the
/// launch's own tag, so two forms never share one. A form keeps its own copy
/// of the organisation and user it was opened in; if they change underneath
/// it, nothing is sent.
class FormController extends GetxController {
  FormController({
    required this.launch,
    required this.submissions,
    required this.options,
    required this.loader,
    required this.store,
    required this.connectivity,
    required this.logic,
    required this.files,
    this.places = const FormPlaces(),
    this.ocrRepository,
    this.ocrDocuments,
  });

  static const maxRows = 200;

  /// A form just fetched by `#tstruct-add` is not fetched again.
  static const openedAge = Duration(seconds: 30);

  final FormLaunch launch;
  final SubmissionRepository submissions;
  final FormOptionsRepository options;
  final OptionsLoader loader;
  final SessionStore store;
  final ConnectivityService connectivity;
  final FormLogicService logic;
  final FormFileRepository files;
  final FormPlaces places;
  final OcrRepository? ocrRepository;
  final OcrDocuments? ocrDocuments;

  /// "Fill from a document", where document reading is wired in.
  late final OcrFillController? ocr = ocrRepository == null
      ? null
      : OcrFillController(
          repository: ocrRepository!,
          documents: ocrDocuments ?? OcrDocuments(),
          connectivity: connectivity,
          form: OcrForm(
            name: () => ocrFormName(definition, launch.name),
            fillable: documentFields,
            valueOf: (name) => fields[name]?.value.value,
            show: _inWords,
            apply: applyDocument,
            remember: _rememberMapping,
            optionsOf: documentOptions,
          ),
        );

  /// Was a map key built in? Null until asked; only a form with a location
  /// field asks.
  final hasMap = Rxn<bool>();

  /// The position being read for fields that start on "here".
  Future<GeoPlace?>? _here;

  /// The one question for the person's position, asked when the first empty
  /// "here" field comes on screen without the permission to read it.
  Future<LocationFix>? _asked;

  final viewState = AppViewState.loading.obs;
  final isSubmitting = false.obs;
  final banner = RxnString();
  final hasBlockingField = false.obs;

  /// The refused fields, listed under the banner.
  final problems = <FormProblem>[].obs;

  /// The banner offers Retry, and for a chat the server refused, saving with
  /// no chat.
  final canRetry = false.obs;
  final canSaveUnposted = false.obs;

  /// A save failed here, or kept answers came back: closing offers to keep
  /// what is filled in.
  bool canKeepAnswers = false;

  static const submittingHint = 'Still submitting. Wait for the answer.';
  static const keptBackText = 'Your kept answers are back.';
  static const attachOfflineText =
      "You're offline. Connect to the internet to attach a file. "
      'Your answers are kept.';
  static const problemsText = 'Some fields need attention.';
  static const fixedProblemsText = "This form can't be sent:";
  static const duplicateChangedText =
      'Your first attempt had already saved. Changes made after it were not '
      'sent: open the record to check.';

  final scroll = ScrollController();

  /// Fixed for this opening: the sending refuses to run if these changed.
  late final String _org = store.orgId ?? '';
  late final String _user = store.userId ?? '';

  /// One id for this opening's save: every try of it carries it, so the
  /// server saves once.
  String get cid => _cid;
  String _cid = newCid();

  /// What went out with a try that was never answered.
  String? _unconfirmed;

  /// The person asked to leave the record out of the chat that refused it.
  bool _isUnposted = false;

  FormDefinition? definition;
  final fields = <String, FieldInput>{};
  final grids = <String, GridInput>{};
  String _initial = '';
  bool _isClosing = false;
  bool _isDisposed = false;
  Worker? _onlineWorker;
  Worker? _personWorker;
  Worker? _reconnectWorker;
  FormShape? _shape;
  Future<bool>? _latestCalc;
  Timer? _calcTimer;
  int _calcRun = 0;
  int _visibilityRun = 0;

  /// Which conditions hold, by `_fieldKey` / `_sectionKey`.
  final _met = <String, bool>{}.obs;

  /// Which `requiredWhen` hold, by `_fieldKey`.
  final _requiredNow = <String, bool>{}.obs;

  /// What each editable calculation last worked out: a value that differs is
  /// the person's own and wins.
  final _calcPut = <String, dynamic>{};

  /// The inherited values: what was asked with, and what was put where.
  String? _inheritKey;
  final _inherited = <String, Object?>{};
  Timer? _inheritTimer;
  int _inheritRun = 0;
  bool _isMonthFirst = false;

  static const calcDelay = Duration(milliseconds: 150);
  static const sourceDelay = Duration(milliseconds: 250);

  /// The last typed field of the form: its action key finishes the typing.
  FieldInput? lastTyped;

  /// Does any field read another (a selection, a fill, a fetch, a booking
  /// time)? When none does, a change needs no looking around.
  bool _hasSources = false;

  /// How a date is shown (`dd/mm/yyyy` unless the form says otherwise); it is
  /// always held and sent as `yyyy-mm-dd`.
  bool get isMonthFirst => _isMonthFirst;

  bool get isOffline => connectivity.state.value != AppConnectivity.online;

  /// A list with nothing kept can't be asked: it says so instead of offering
  /// a retry. The sample data always says so, to be seen without a server.
  bool get isConnectNeeded => isOffline || SeedUi.isActive;

  /// What goes out as `chat`: only a shared thread's own id (`FormChatRule`);
  /// never a direct chat, a team group or the Work Space.
  String? get chatToSend => launch.mode == FormMode.create && !_isUnposted
      ? FormChatRule.chatFor(launch.convId)
      : null;

  bool get isEncryptedChat => launch.convId != null && launch.isEncryptedChat;

  bool get isDirty => definition != null && _snapshot() != _initial;

  @override
  void onInit() {
    super.onInit();
    // A form that couldn't be opened offline tries again when the network
    // returns.
    _onlineWorker = ever(connectivity.state, (state) {
      if (state != AppConnectivity.online) return;
      if (banner.value == SubmitOutcome.offlineText) _clearBanner();
      if (viewState.value == AppViewState.offline)
        fireAndLog('form_controller', () => _load());
      if (definition != null) {
        _refreshSources();
        _scheduleInherit();
      }
    });
    _personWorker = ever(logic.personVersion, (_) => _scheduleCalc());
    _reconnectWorker = ever(loader.reconnects, (_) {
      if (definition != null) _refreshSources();
    });
    ocr?.check();
    fireAndLog('form_controller', () => _load());
  }

  Future<void> retry() => _load();

  Future<void> _load() async {
    viewState.value = AppViewState.loading;
    final isOnline = connectivity.state.value == AppConnectivity.online;
    final def = await submissions.definition(
      launch.name,
      scope: launch.scope,
      maxAge: launch.mode == FormMode.create ? openedAge : null,
    );
    if (def == null || !def.isFull) {
      viewState.value = isOnline ? AppViewState.error : AppViewState.offline;
      return;
    }
    if (_isDisposed || definition != null) return;
    definition = def;
    _hasSources = def.fields.any(
      (f) =>
          f.type == 'selection' ||
          f.type == 'fill' ||
          f.type == 'slot' ||
          f.inherit != null ||
          FormRules.askedSource(f) != null ||
          FormRules.hasFetch(f),
    );
    _shape = FormShape(def.raw);
    _isMonthFirst = idText(def.raw['dateFormat']).toLowerCase() == 'mm/dd/yyyy';
    await logic.setDateFormat(_isMonthFirst ? 'mm/dd/yyyy' : 'dd/mm/yyyy');
    await logic.ensurePerson();
    // Answers the person kept, or what an older version left queued, come
    // back.
    final legacy = launch.legacy;
    final kept = legacy == null ? await _readKept() : null;
    final restored = legacy?.values ?? kept?.values;
    if (_isDisposed) return;
    _cid = legacy?.cid ?? kept?.cid ?? _cid;
    _build(
      def,
      restored ?? launch.savedValues,
      // The record's labels name its saved values, not what was typed since.
      labels: restored == null ? launch.savedLabels : const {},
      isRestored: restored != null,
    );
    _startSources();
    await _calc();
    if (_isDisposed) return;
    // Restored answers count as unsaved, so closing asks first.
    _initial = restored == null ? _snapshot() : '';
    canKeepAnswers = restored != null;
    if (kept != null) banner.value = keptBackText;
    if (legacy != null && legacy.mayBeSaved) banner.value = legacy.note;
    if (launch.errorDetails != null) showServerErrors(launch.errorDetails);
    fireAndLog(
      'form_controller',
      () => options.markUsed(launch.name, def.scope, def.caption),
    );
    viewState.value = AppViewState.content;
  }

  /// A new record's answers are kept by form, an edit's by record.
  String get _keptKey => launch.isEdit
      ? launch.submissionId ?? ''
      : SubmissionRepository.newKey(launch.name);

  Future<KeptAnswers?> _readKept() async {
    try {
      return await submissions.kept(_keptKey);
    } catch (e, st) {
      AppLog.e('form_controller', e, st, 'read kept answers');
      return null;
    }
  }

  /// Closing with "Discard": what was restored into the form goes too.
  Future<void> discard() async {
    if (definition == null) return;
    await _dropRestored();
  }

  /// Closing with "Keep answers": they come back the next time this form is
  /// opened. False when they could not be stored.
  Future<bool> keep() async {
    if (definition == null) return false;
    try {
      await _storeAnswers();
      final legacy = launch.legacy;
      if (legacy != null) await submissions.discardLegacy(legacy);
      return true;
    } catch (e, st) {
      AppLog.e('form_controller', e, st, 'keep answers');
      AppNotices.warning("Your answers couldn't be kept.");
      return false;
    }
  }

  Future<void> _storeAnswers() => submissions.keepAnswers(
    _keptKey,
    buildValues(),
    org: _org,
    user: _user,
    cid: _unconfirmed == null ? null : cid,
  );

  Future<void> _dropRestored() async {
    try {
      await submissions.dropKept(_keptKey);
      final legacy = launch.legacy;
      if (legacy != null) await submissions.discardLegacy(legacy);
    } catch (e, st) {
      AppLog.e('form_controller', e, st, 'drop restored answers');
    }
  }

  void _build(
    FormDefinition def,
    Map<String, dynamic>? saved, {
    Map<String, dynamic> labels = const {},
    bool isRestored = false,
  }) {
    final now = DateTime.now();
    final isEdit = (launch.isEdit || isRestored) && saved != null;
    for (final f in def.fields) {
      if (def.isGridSection(f.section)) continue;
      final initial = isEdit
          ? FormRules.fromSaved(f, saved[f.name])
          : FormRules.startingValue(f, now);
      final input = FieldInput(f, initial);
      if (isEdit) input.keepLabels(labels[f.name], initial);
      input.isNew = !isEdit;
      fields[f.name] = input;
    }
    lastTyped = _lastTypedOf(def);
    for (final s in def.sections) {
      if (!s.isGrid) continue;
      // A hidden column made for the person stays in the rows: it is worked
      // out and sent, only never drawn.
      final columns = [
        for (final c in def.columnsOf(s.name))
          if (!c.isHidden || FormRules.isMadeFor(c)) c,
      ];
      final grid = GridInput(s, columns);
      final savedRows = isEdit ? saved[s.name] : null;
      if (savedRows is List) {
        for (final row in savedRows) {
          if (row is! Map) continue;
          final input = _row(columns, row, now, isSaved: true);
          final index = grid.rows.length;
          input.fields.forEach((name, cell) {
            cell.keepLabels(labels['${s.name}.$index.$name'], cell.value.value);
          });
          grid.rows.add(input);
        }
      }
      if (grid.rows.isEmpty) {
        grid.rows.add(_row(columns, const {}, now, isSaved: false));
      }
      grids[s.name] = grid;
    }
    if (def.fields.any((f) => f.type == 'location')) {
      fireAndLog('form_controller', () async {
        final isAvailable = await places.maps.isAvailable();
        if (!_isDisposed) hasMap.value = isAvailable;
      });
    }
    for (final input in fields.values) {
      _prepare(input);
    }
    for (final grid in grids.values) {
      for (final row in grid.rows) {
        _prepareRow(row);
      }
    }
    final unknown = {
      for (final f in def.fields)
        if (!FormRules.isSupported(f)) f.type,
    };
    for (final type in unknown) {
      AppLog.w('form', 'unknown field type $type');
    }
    hasBlockingField.value = def.fields.any(
      (f) => f.isRequired && !FormRules.isSupported(f) && !f.hasCalc,
    );
    if (hasBlockingField.value) {
      banner.value =
          "This form has a required field mobile can't fill yet, so it can't be sent from here.";
    }
  }

  RowInput _row(
    List<FormFieldDef> columns,
    Map saved,
    DateTime now, {
    required bool isSaved,
  }) {
    final row = RowInput({
      for (final c in columns)
        c.name: FieldInput(
          c,
          isSaved
              ? FormRules.fromSaved(c, saved[c.name])
              : FormRules.startingValue(c, now),
        ),
    });
    if (!isSaved) {
      row.fields.forEach((name, input) {
        input.isNew = true;
        row.prefilled[name] = input.value.value;
      });
    }
    return row;
  }

  void _prepareRow(RowInput row) {
    for (final input in row.fields.values) {
      _prepare(input, row: row);
    }
  }

  // ---- what is shown --------------------------------------------------------------

  Object? _valueOf(String name, RowInput? row) {
    final inRow = row?.fields[name];
    if (inRow != null) return inRow.value.value;
    return fields[name]?.value.value;
  }

  /// A field is shown when it is not hidden (`statusLocked`, the status and
  /// completion of a ticket form, is kept by the server and never shown or
  /// sent, as on the web), then its own condition and its section's both
  /// hold. A grid field's condition looks at its own row first. The
  /// conditions are answered by the form logic (`_updateVisibility`, after
  /// the calculations); this reads the last answer, so an Obx around it
  /// rebuilds when they change. A condition not answered yet counts as met.
  bool isVisible(FormFieldDef f, {RowInput? row}) =>
      definition != null && !f.isNeverDrawn && _isCounted(f, row: row);

  /// Can [f] start or stop being required while the form is open?
  bool watchesRequired(FormFieldDef f) =>
      f.requiredWhen != null &&
      !f.isRequired &&
      !f.isAutoFill &&
      f.type != 'autogenerate';

  /// Can a switch of the form lock and unlock [f] while it is open?
  bool watchesLock(FormFieldDef f, {RowInput? row}) {
    final inherit = f.inherit;
    return inherit != null &&
        row == null &&
        fields.containsKey(idText(inherit['lock'])) &&
        !(f.isReadOnly || f.hasCalc && !f.isCalcEditable);
  }

  /// `required`, or its `requiredWhen` holds now.
  bool isRequiredNow(FormFieldDef f, {RowInput? row}) =>
      f.isRequired ||
      (f.requiredWhen != null &&
          !f.isAutoFill &&
          f.type != 'autogenerate' &&
          (_requiredNow[_fieldKey(f, row)] ?? false));

  /// Shown but not changed by the person: read only, a calculation that may
  /// not be typed over (never inside a grid), or the chosen record's value.
  bool isLocked(FormFieldDef f, {RowInput? row}) =>
      f.isReadOnly && f.type != 'autogenerate' ||
      f.hasCalc && (!f.isCalcEditable || row != null) ||
      isInheritLocked(f, row: row);

  /// `inherit` holds the field until its switch says Yes (always, with no
  /// switch). Only outside grids, as the server applies it.
  bool isInheritLocked(FormFieldDef f, {RowInput? row}) {
    final inherit = f.inherit;
    if (inherit == null || row != null) return false;
    final lock = idText(inherit['lock']);
    return lock.isEmpty || !FormRules.isYes(fields[lock]?.value.value);
  }

  /// Does the field take part (conditions hold), shown or not?
  bool _isCounted(FormFieldDef f, {RowInput? row}) {
    final def = definition;
    if (def == null) return false;
    final section = def.sectionOf(f.section);
    if (section != null && !isSectionVisible(section)) return false;
    return f.condition == null || (_met[_fieldKey(f, row)] ?? true);
  }

  static String _fieldKey(FormFieldDef f, RowInput? row) =>
      row == null ? f.name : '${f.name}@${row.id}';

  static String _sectionKey(FormSectionDef s) => '\u00a7${s.name}';

  /// The values a condition reads: the fields by name, a switch as `Yes` or
  /// `No`, a list kept as a list.
  static Map<String, dynamic> _conditionScope(Map<String, FieldInput> inputs) {
    final out = <String, dynamic>{};
    inputs.forEach((name, input) {
      final v = input.value.value;
      // Text of spaces is nothing, as the server reads it.
      if (v == null || (v is String && v.trim().isEmpty)) return;
      out[name] = input.def.type == 'toggle'
          ? FormLogicValues.value('toggle', v)
          : v;
    });
    return out;
  }

  /// Asks the logic which conditions hold for the answers as they are now.
  /// False when it could not answer.
  Future<bool> _updateVisibility() async {
    final def = definition;
    if (def == null || _isDisposed) return false;
    final run = ++_visibilityRun;
    final items = <Map<String, dynamic>>[
      for (final s in def.sections)
        if (s.condition != null) {'k': _sectionKey(s), 'c': s.condition},
      for (final f in def.fields)
        if (f.condition != null && !def.isGridSection(f.section))
          {'k': _fieldKey(f, null), 'c': f.condition},
      for (final g in grids.values)
        for (final row in g.rows)
          for (final c in g.columns)
            if (c.condition != null)
              {
                'k': _fieldKey(c, row),
                'c': c.condition,
                'r': _conditionScope(row.fields),
              },
    ];
    if (items.isEmpty) {
      if (_met.isNotEmpty) _met.clear();
    } else {
      final r = await logic.evalConditions(_conditionScope(fields), items);
      if (_isDisposed) return false;
      if (run != _visibilityRun) return _latestCalc ?? Future.value(true);
      if (!r.isOk) return false;
      if (!mapEquals(r.value!, _met)) _met.assignAll(r.value!);
    }
    return _updateRequired(def, run);
  }

  /// `requiredWhen` is judged against the values that count: those of the
  /// fields whose own and section conditions hold.
  Future<bool> _updateRequired(FormDefinition def, int run) async {
    Map<String, dynamic> counted(
      Map<String, FieldInput> inputs,
      RowInput? row,
    ) => _conditionScope({
      for (final e in inputs.entries)
        if (_isCounted(e.value.def, row: row)) e.key: e.value,
    });
    final items = <Map<String, dynamic>>[
      for (final f in def.fields)
        if (f.requiredWhen != null && !def.isGridSection(f.section))
          {'k': _fieldKey(f, null), 'c': f.requiredWhen},
      for (final g in grids.values)
        for (final row in g.rows)
          for (final c in g.columns)
            if (c.requiredWhen != null)
              {
                'k': _fieldKey(c, row),
                'c': c.requiredWhen,
                'r': counted(row.fields, row),
              },
    ];
    if (items.isEmpty) {
      if (_requiredNow.isNotEmpty) _requiredNow.clear();
      return true;
    }
    final r = await logic.evalConditions(counted(fields, null), items);
    if (_isDisposed) return false;
    if (run != _visibilityRun) return _latestCalc ?? Future.value(true);
    if (!r.isOk) return false;
    if (!mapEquals(r.value!, _requiredNow)) _requiredNow.assignAll(r.value!);
    return true;
  }

  /// Does the value go into the record? What is shown does; so does a hidden
  /// field made for the person (calc, fetch, fill), which only stays off the
  /// screen.
  bool _isSent(FormFieldDef f, {RowInput? row}) =>
      f.raw['hidden'] == true && FormRules.isMadeFor(f)
      ? _isCounted(f, row: row)
      : isVisible(f, row: row);

  /// True when showing this field depends on other answers (its own
  /// condition or its section's). Only those need to watch values.
  bool hasCondition(FormFieldDef f) =>
      f.condition != null ||
      definition?.sectionOf(f.section)?.condition != null;

  bool get hasSectionConditions =>
      definition?.sections.any((s) => s.condition != null) ?? false;

  bool isSectionVisible(FormSectionDef s) =>
      s.condition == null || (_met[_sectionKey(s)] ?? true);

  /// The sections to show, in order, with those whose condition fails left
  /// out. Reads the values the conditions depend on.
  List<String> visibleSections() {
    final def = definition;
    if (def == null) return const [];
    return [
      for (final name in def.sectionOrder)
        if (name.isEmpty ||
            (isSectionVisible(def.sectionOf(name)!) &&
                def.fieldsOf(name).any((f) => !f.isNeverDrawn)))
          name,
    ];
  }

  // ---- editing -----------------------------------------------------------------------

  void setValue(FieldInput f, Object? value, {RowInput? row}) {
    f.value.value = value;
    if (f.error.value != null) f.error.value = null;
    _clearProblem(f);
    // What the person puts in belongs to the list that is on screen.
    f.parentKey = f.request?.key;
    f.mustRefit = false;
    _propagate(f, row, isByPerson: true);
    _scheduleCalc();
  }

  /// An edited field leaves the banner's list; the banner goes with the last.
  void _clearProblem(FieldInput f) {
    if (hasBlockingField.value || banner.value == null) return;
    if (problems.isNotEmpty) {
      problems.removeWhere((p) => identical(p.target, f.key));
      if (problems.isNotEmpty) return;
    }
    _clearBanner();
  }

  void _clearBanner() {
    if (hasBlockingField.value) return;
    banner.value = null;
    problems.clear();
    canRetry.value = false;
    canSaveUnposted.value = false;
  }

  /// A value changed, by the person or by the form itself (a calculation, a
  /// fill, a fetch): everything that reads it follows.
  void _propagate(FieldInput f, RowInput? row, {bool isByPerson = false}) {
    _refitDependents(f, row);
    _afterChange(f, row, isByPerson: isByPerson);
  }

  /// A choice taken from a menu, kept so it can be read and filled from
  /// even when it is not on the first page of its list.
  void remember(FieldInput f, FormChoice choice) =>
      f.picked[choice.value] = choice;

  /// The captions of the fields a dropdown still needs: its source's
  /// parameters, or the field a cascading list depends on.
  List<String> waitingNamesOf(FieldInput input, {RowInput? row}) {
    if (FormRules.askedSource(input.def) != null) {
      return input.phase.value == OptionsPhase.waitingForParent
          ? input.waitingFor.toList()
          : const [];
    }
    final dep = input.def.raw['dependsOn'];
    if (dep is! Map || input.def.options.isEmpty) return const [];
    final parent = idText(dep['field']);
    return idText(_valueOf(parent, row)).trim().isEmpty
        ? [definition?.captionOf(parent) ?? parent]
        : const [];
  }

  /// A cascading list drops its value when the list it depends on changes
  /// and the value no longer fits.
  void _refitDependents(FieldInput changed, RowInput? row) {
    final inputs = row?.fields ?? fields;
    for (final other in inputs.values) {
      final dep = other.def.raw['dependsOn'];
      if (dep is! Map || idText(dep['field']) != changed.def.name) continue;
      final shown = shownChoices(other, row: row);
      final value = other.value.value;
      if (shown == null || value == null) continue;
      final fits = {for (final c in shown) c.value};
      if (value is List) {
        final keep = [
          for (final e in value)
            if (idText(e) == 'All' || fits.contains(idText(e))) e,
        ];
        if (keep.length != value.length) setValue(other, keep, row: row);
      } else if (idText(value) != 'All' && !fits.contains(idText(value))) {
        setValue(other, null, row: row);
      }
    }
  }

  /// The choices a list offers now. A list that depends on another field
  /// offers what the server marked for that field's value (`optionProps`),
  /// nothing until that field is filled.
  List<FormChoice>? shownChoices(FieldInput input, {RowInput? row}) {
    final all = input.choices.value;
    final dep = input.def.raw['dependsOn'];
    if (all == null || dep is! Map || input.def.options.isEmpty) return all;
    final have = idText(_valueOf(idText(dep['field']), row)).trim();
    if (have.isEmpty) return const [];
    final props = input.def.raw['optionProps'];
    bool fits(Object? prop) => [
      for (final p in prop is List ? prop : [prop])
        idText(p).trim().toLowerCase(),
    ].contains(have.toLowerCase());
    return [
      for (final c in all)
        if (fits(props is Map ? props[c.value] : null)) c,
    ];
  }

  RowInput? addRow(GridInput grid) {
    if (grid.rows.length >= maxRows) return null;
    final row = _row(grid.columns, const {}, DateTime.now(), isSaved: false);
    grid.rows.add(row);
    _prepareRow(row);
    grid.error.value = null;
    // At once: until its conditions are answered a new row shows every column.
    _calcTimer?.cancel();
    fireAndLog('form_controller', _calc);
    return row;
  }

  void removeRow(GridInput grid, RowInput row) {
    grid.rows.remove(row);
    for (final input in row.fields.values) {
      input.choicesTimer?.cancel();
      input.fetchTimer?.cancel();
      input.choicesRun++;
    }
    // The row's editors are still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
    _scheduleCalc();
  }

  // ---- sources: selection, fill, fetch, files, slots, payment --------------------

  static const _typedKinds = {
    'text',
    'email',
    'url',
    'mobile',
    'wholenumber',
    'number',
    'barcode',
  };

  FieldInput? _lastTypedOf(FormDefinition def) {
    FieldInput? last;
    for (final f in def.fields) {
      final input = fields[f.name];
      if (input == null || f.isNeverDrawn) continue;
      if (f.hasCalc && !f.isCalcEditable || f.isReadOnly) continue;
      if (_typedKinds.contains(f.type)) last = input;
    }
    return last;
  }

  /// Starts what a field needs on its own when the form opens.
  void _prepare(FieldInput input, {RowInput? row}) {
    switch (input.def.type) {
      case 'location':
        if (_wantsHere(input)) {
          fireAndLog(
            'form_controller',
            () => input.hereRead = _startHere(input, row: row),
          );
        }
      case 'list' || 'selection':
        if (FormRules.askedSource(input.def) != null) {
          // A list nobody sees is not asked for.
          if (!input.def.isNeverDrawn) loadSelection(input, row: row);
        } else if (input.def.type == 'list') {
          fireAndLog('form_controller', () => loadChoices(input));
        }
      case 'file':
        final ids = input.value.value;
        if (ids is List) {
          for (final id in ids) {
            final known = launch.savedFiles[idText(id)];
            input.files.add(
              FormFileItem(
                name: known?.name ?? 'Attached file',
                size: known?.size ?? 0,
                mime: known?.mime ?? '',
                id: idText(id),
              ),
            );
          }
        }
    }
  }

  void _startSources() {
    for (final input in fields.values) {
      if (FormRules.hasFetch(input.def)) _scheduleFetch(input);
    }
    _scheduleInherit();
  }

  // ---- inherit: values that start from the record chosen in a drop down ----------

  /// Asks the server again whenever a drop down that chooses the record, or a
  /// switch that unlocks a field, changes. With no connection the fields stay
  /// as they are: the server sets them again when the record is saved.
  void _scheduleInherit() {
    final def = definition;
    if (def == null) return;
    final inheriting = [
      for (final f in def.fields)
        if (f.inherit != null && fields.containsKey(f.name)) f,
    ];
    if (inheriting.isEmpty) return;
    final watched = {
      for (final f in inheriting) ...[
        idText(f.inherit!['from']),
        idText(f.inherit!['lock']),
      ],
    }..remove('');
    final key = jsonEncode({
      for (final n in watched.toList()..sort()) n: fields[n]?.value.value,
    });
    if (key == _inheritKey) return;
    _inheritTimer?.cancel();
    final run = ++_inheritRun;
    if (isOffline) {
      _inheritKey = null;
      return;
    }
    _inheritKey = key;
    _inheritTimer = Timer(
      sourceDelay,
      () => fireAndLog('form_controller', () => _inherit(inheriting, run)),
    );
  }

  Future<void> _inherit(List<FormFieldDef> inheriting, int run) async {
    final def = definition;
    if (def == null || _isDisposed) return;
    final answer = await options.inherit(launch.name, def.scope, {
      for (final e in fields.entries)
        if (FormRules.isFilled(e.value.value.value)) e.key: e.value.value.value,
    });
    if (_isDisposed || run != _inheritRun) return;
    if (answer == null) {
      _inheritKey = null;
      return;
    }
    final updates = FormRules.inheritUpdates(
      current: {
        for (final f in inheriting) f.name: fields[f.name]!.value.value,
      },
      answer: answer,
      locked: {
        for (final f in inheriting)
          if (isInheritLocked(f)) f.name,
      },
      last: _inherited,
    );
    for (final e in updates.entries) {
      final input = fields[e.key]!;
      final next = e.value == null
          ? null
          : FormRules.fromSaved(input.def, e.value);
      input.apply(next);
      setValue(input, next);
    }
  }

  /// The network is back: what could not be asked is asked again.
  void _refreshSources() {
    final pairs = <(FieldInput, RowInput?)>[
      for (final i in fields.values) (i, null),
      for (final g in grids.values)
        for (final r in g.rows)
          for (final i in r.fields.values) (i, r),
    ];
    for (final (input, row) in pairs) {
      final isBehind =
          input.phase.value == OptionsPhase.error || input.isStaleChoices.value;
      if (isBehind && !input.def.isNeverDrawn) {
        if (FormRules.askedSource(input.def) != null) {
          loadSelection(input, row: row, isForced: true);
        } else if (input.def.type == 'list') {
          fireAndLog('form_controller', () => retryChoices(input));
        }
      }
      if (row == null &&
          FormRules.hasFetch(input.def) &&
          input.note.value != null) {
        input.fetchKey = null;
        _scheduleFetch(input);
      }
    }
  }

  Map? _params(Map? source) {
    final params = source?['params'];
    return params is Map ? params : null;
  }

  Map? _fetchSource(FormFieldDef f) =>
      f.raw['fetch'] is Map ? f.raw['fetch'] as Map : null;

  /// The ids of the fields a source takes its parameters from.
  List<String> _paramFields(Map? source) => [
    for (final spec in (_params(source)?.values ?? const []))
      if (spec is Map && spec['field'] != null) idText(spec['field']),
  ];

  /// The values the server needs to answer (it reads them by the field the
  /// parameter is taken from; a cell's own row wins over the form), and the
  /// captions of the required fields still empty.
  (Map<String, dynamic>, List<String>) _sourceValues(
    Map? source, {
    RowInput? row,
  }) {
    final values = <String, dynamic>{};
    final waiting = <String>[];
    for (final spec in (_params(source)?.values ?? const [])) {
      if (spec is! Map || spec['field'] == null) continue;
      final id = idText(spec['field']);
      final v = _valueOf(id, row);
      if (FormRules.isFilled(v)) {
        values[id] = FormRules.plain(v);
      } else if (spec['optional'] == true) {
        values.putIfAbsent(id, () => '');
      } else {
        waiting.add(definition?.captionOf(id) ?? id);
      }
    }
    return (values, waiting);
  }

  // ---- the lists asked of the server --------------------------------------------

  /// Brings a dropdown in line with the values it reads: waiting while a
  /// required one is empty (nothing is sent), else the list for exactly these
  /// values, from what is held or asked after [delay].
  void loadSelection(
    FieldInput f, {
    RowInput? row,
    Duration delay = Duration.zero,
    bool isForced = false,
  }) {
    final def = definition;
    final source = FormRules.askedSource(f.def);
    if (def == null || source == null || _isDisposed) return;
    final (values, waiting) = _sourceValues(source, row: row);
    if (waiting.isNotEmpty) {
      _dropAsk(f);
      f.waitingFor.assignAll(waiting);
      f.phase.value = OptionsPhase.waitingForParent;
      return;
    }
    final request = _requestFor(def, f.def, source, values);
    if (!isForced &&
        f.request?.key == request.key &&
        f.phase.value != OptionsPhase.error) {
      return;
    }
    _dropAsk(f);
    f.request = request;
    f.parentKey ??= request.key;
    f.waitingFor.clear();
    final held = isForced ? null : loader.peek(request);
    if (held != null) {
      _takeList(f, row, request, held);
      return;
    }
    // Never the last parents' list while the new one is on its way.
    f.phase.value = OptionsPhase.loading;
    final run = f.choicesRun;
    void ask() =>
        fireAndLog('form_controller', () => _askList(f, row, request, run));
    if (delay == Duration.zero) {
      ask();
    } else {
      f.choicesTimer = Timer(delay, ask);
    }
  }

  OptionsRequest _requestFor(
    FormDefinition def,
    FormFieldDef f,
    Map source,
    Map<String, dynamic> values,
  ) => OptionsRequest(
    form: launch.name,
    scope: def.scope,
    field: f.name,
    values: values,
    rev: def.rev,
    isQuery: source['type'] == 'query',
    valueColumn: idText(source['valueColumn']),
    labelColumn: idText(source['labelColumn']),
  );

  /// Whatever was held or on its way for [f] no longer counts.
  void _dropAsk(FieldInput f) {
    f.choicesTimer?.cancel();
    f.choicesRun++;
    f.request = null;
    f.choices.value = null;
    f.choicesError.value = null;
    f.isTruncated.value = false;
    f.isStaleChoices.value = false;
  }

  Future<void> _askList(
    FieldInput f,
    RowInput? row,
    OptionsRequest request,
    int run,
  ) async {
    bool isCurrent() => !_isDisposed && run == f.choicesRun;
    try {
      final rows = await loader.load(request, isWanted: isCurrent);
      if (isCurrent()) _takeList(f, row, request, rows);
    } on OptionsDropped {
      return;
    } on SocketCallError catch (e) {
      if (isCurrent()) _failList(f, OptionsLoader.messageOf(e));
    } catch (e, st) {
      // The type only: an error's words can carry values.
      AppLog.e('form_controller', e.runtimeType, st, 'options');
      if (isCurrent()) _failList(f, "Couldn't load the choices.");
    }
  }

  void _failList(FieldInput f, String message) {
    f.choices.value = null;
    f.choicesError.value = message;
    // The box typed into instead starts from what is held.
    if (f.value.value is! List) f.apply(f.value.value);
    f.phase.value = OptionsPhase.error;
  }

  void _takeList(
    FieldInput f,
    RowInput? row,
    OptionsRequest request,
    FieldRows rows,
  ) {
    if (rows.isWaiting) {
      // Not an empty list, and asking again would change nothing.
      f.choices.value = null;
      f.waitingFor.assignAll([
        for (final id in _paramFields(FormRules.askedSource(f.def)))
          definition?.captionOf(id) ?? id,
      ]);
      f.phase.value = OptionsPhase.waitingForParent;
      return;
    }
    f.isFreshChoices = !rows.isStale;
    f.isStaleChoices.value = rows.isStale;
    f.isTruncated.value = rows.isTruncated;
    f.choices.value = rows.choices;
    f.phase.value = OptionsPhase.ready;
    if (!rows.isStale) {
      final isOfOtherParents = f.mustRefit || f.parentKey != request.key;
      f.parentKey = request.key;
      f.mustRefit = false;
      if (isOfOtherParents) _dropUnoffered(f, rows.choices, row);
    }
    _refill(f, row);
  }

  void retrySelection(FieldInput f, {RowInput? row}) =>
      loadSelection(f, row: row, isForced: true);

  /// A searched or later page of a long list from Connectum. Throws
  /// [SocketCallError].
  Future<FieldRows> searchChoices(
    FieldInput f,
    String search,
    int offset,
  ) async {
    final request = f.request;
    if (request == null) return const FieldRows();
    return loader.load(
      request.page(search, offset, OptionsLoader.pageSize),
      isWanted: () => !_isDisposed,
      isReusable: false,
    );
  }

  /// A chosen value the new parents' list does not offer is dropped; several
  /// keep the ones that are still on offer.
  void _dropUnoffered(FieldInput f, List<FormChoice> offered, RowInput? row) {
    if (isInheritLocked(f.def, row: row)) return;
    final fits = {for (final c in offered) c.value};
    final value = f.value.value;
    // The server's message about this choice stays next to the field.
    final said = f.error.value;
    if (value is List) {
      final keep = [
        for (final e in value)
          if (fits.contains(idText(e))) e,
      ];
      if (keep.length == value.length) return;
      setValue(f, keep, row: row);
    } else {
      if (idText(value).isEmpty || fits.contains(idText(value))) return;
      f.apply(null);
      setValue(f, null, row: row);
    }
    f.error.value ??= said;
  }

  /// Everything that reads [changed]: a selection that takes its parameters
  /// from it, a fill that copies from it, a fetch that asks with it, a
  /// booking time of the person it names.
  void _afterChange(
    FieldInput changed,
    RowInput? row, {
    bool isByPerson = false,
  }) {
    if (!_hasSources) return;
    if (row == null) _scheduleInherit();
    final name = changed.def.name;
    final pairs = <(FieldInput, RowInput?)>[
      if (row != null)
        for (final i in row.fields.values) (i, row),
      for (final i in fields.values) (i, null),
      if (row == null)
        for (final g in grids.values)
          for (final r in g.rows)
            for (final i in r.fields.values) (i, r),
    ];
    for (final (other, otherRow) in pairs) {
      if (identical(other, changed)) continue;
      final f = other.def;
      if (f.type == 'fill') {
        if (idText(f.raw['fillFrom']) == name) _fill(other, changed, otherRow);
        continue;
      }
      if (f.type == 'slot') {
        if (idText(f.raw['of']) == name) {
          other.slotDays.value = null;
          other.slotPerson = null;
          if (other.value.value != null) setValue(other, null, row: otherRow);
        }
        continue;
      }
      if (!f.isNeverDrawn &&
          _paramFields(FormRules.askedSource(f)).contains(name)) {
        if (isByPerson) other.mustRefit = true;
        loadSelection(other, row: otherRow, delay: sourceDelay);
      }
      if (otherRow == null &&
          FormRules.hasFetch(f) &&
          _paramFields(_fetchSource(f)).contains(name)) {
        _scheduleFetch(other);
      }
    }
  }

  // ---- fill ----

  /// Copies a column of the chosen item into a fill field, with no call.
  /// Several chosen at once copy nothing.
  void _fill(FieldInput fill, FieldInput from, RowInput? row) {
    final v = from.value.value;
    if (v is List) return;
    final picked = idText(v);
    String got = '';
    if (picked.isNotEmpty) {
      final choice =
          from.choices.value?.where((c) => c.value == picked).firstOrNull ??
          from.picked[picked];
      if (choice == null) return;
      final prop = idText(fill.def.raw['sourceProp']);
      final raw = choice.raw;
      got = prop.isEmpty
          ? idText(raw?['value'] ?? raw?['name'] ?? choice.label)
          : idText(raw?[prop]);
    }
    final next = got.isEmpty ? null : got;
    if (fill.value.value == next) return;
    fill.apply(next);
    fill.error.value = null;
    _propagate(fill, row);
    _scheduleCalc();
  }

  /// A selection's choices arrived: the fill fields that copy from it and are
  /// still empty are filled.
  void _refill(FieldInput from, RowInput? row) {
    if (!FormRules.isFilled(from.value.value)) return;
    final inputs = row?.fields ?? fields;
    for (final other in inputs.values) {
      if (other.def.type == 'fill' &&
          idText(other.def.raw['fillFrom']) == from.def.name &&
          !FormRules.isFilled(other.value.value)) {
        _fill(other, from, row);
      }
    }
  }

  // ---- fetch ----

  /// A field that fills itself asks again [sourceDelay] after the last change
  /// of a field it depends on. A value the person typed is never overruled:
  /// the answer only replaces an empty value or the one a fetch put there.
  void _scheduleFetch(FieldInput f) {
    final (values, waiting) = _sourceValues(_fetchSource(f.def));
    final key = jsonEncode(values);
    if (f.fetchKey == key && waiting.isEmpty) return;
    final first = f.fetchKey == null;
    f.fetchKey = waiting.isEmpty ? key : '';
    f.fetchTimer?.cancel();
    final run = ++f.fetchRun;
    if (waiting.isNotEmpty) {
      f.waitingFor.assignAll(waiting);
      f.note.value = null;
      if (!first) _settleFetch(f, null);
      return;
    }
    f.waitingFor.clear();
    if (connectivity.state.value != AppConnectivity.online) {
      f.note.value = "Will fill when you're online";
      f.fetchKey = null;
      return;
    }
    f.note.value = null;
    f.fetchTimer = Timer(
      sourceDelay,
      () => fireAndLog('form_controller', () => _fetch(f, values, run)),
    );
  }

  Future<void> _fetch(
    FieldInput f,
    Map<String, dynamic> values,
    int run,
  ) async {
    final def = definition;
    if (def == null) return;
    bool isCurrent() => !_isDisposed && run == f.fetchRun;
    try {
      final res = await loader.load(
        OptionsRequest(
          form: launch.name,
          scope: def.scope,
          field: f.def.name,
          values: values,
          rev: def.rev,
          isQuery: _fetchSource(f.def)?['type'] == 'query',
          limit: 1,
        ),
        isWanted: isCurrent,
        isReusable: false,
      );
      if (!isCurrent() || res.isWaiting) return;
      _settleFetch(f, _fetched(f.def, res.choices.firstOrNull));
    } on OptionsDropped {
      return;
    } on SocketCallError catch (e) {
      if (!isCurrent()) return;
      f.fetchKey = null;
      if (e.isConnectionGap) {
        f.note.value = "Will fill when you're online";
      } else {
        _settleFetch(f, null);
      }
    }
  }

  /// The row's value made to fit the field: a number or nothing for a number
  /// field, one of its own options for a list, text as it is otherwise.
  String? _fetched(FormFieldDef f, FormChoice? row) {
    final raw = row == null ? '' : idText(row.value);
    if (raw.isEmpty) return null;
    if (f.type == 'list') {
      final want = raw.trim().toLowerCase();
      return f.options.where((o) => o.trim().toLowerCase() == want).firstOrNull;
    }
    if (f.type == 'number' || f.type == 'wholenumber') {
      final n = num.tryParse(raw.trim());
      if (n == null || !n.isFinite) return null;
      if (f.type == 'wholenumber' && n != n.truncate()) return null;
      return f.type == 'wholenumber' ? '${n.truncate()}' : raw.trim();
    }
    return raw;
  }

  void _settleFetch(FieldInput f, String? found) {
    final current = idText(f.value.value);
    final isMine =
        current.isEmpty || (f.lastFetched != null && current == f.lastFetched);
    if (!isMine) return;
    final next = found ?? '';
    f.lastFetched = found;
    if (current == next) return;
    f.apply(next.isEmpty ? null : next);
    f.error.value = null;
    _propagate(f, null);
    _scheduleCalc();
  }

  // ---- booking times ----

  Future<void> loadSlots(FieldInput f, {RowInput? row}) async {
    final person = idText(_valueOf(idText(f.def.raw['of']), row));
    if (person.isEmpty) return;
    if (f.slotPerson == person && f.slotDays.value != null) return;
    f.isLoadingSlots.value = true;
    f.slotError.value = null;
    final days = await options.slots(person);
    if (_isDisposed) return;
    f.isLoadingSlots.value = false;
    if (days == null) {
      f.slotError.value = 'Needs a connection to load the times';
      return;
    }
    f.slotPerson = person;
    f.slotDays.value = days;
  }

  /// The caption of the field a booking time names, for "Choose X first".
  String slotOfCaption(FormFieldDef f) =>
      definition?.captionOf(idText(f.raw['of'])) ?? idText(f.raw['of']);

  bool hasSlotPerson(FormFieldDef f, {RowInput? row}) =>
      idText(_valueOf(idText(f.raw['of']), row)).isNotEmpty;

  // ---- location ----

  /// What the person picked, or null to clear. The point is held at once; its
  /// address is added when the geocoder gives one.
  void setPlace(FieldInput input, GeoPlace? place, {RowInput? row}) {
    input.locationProblem.value = null;
    input.note.value = null;
    setValue(input, place?.toValue(), row: row);
    if (place != null && !place.hasAddress) {
      fireAndLog('form_controller', () => _addAddress(input, place, row));
    }
  }

  /// "Use my location". [explain] is shown before a system prompt.
  Future<void> captureLocation(
    FieldInput input, {
    RowInput? row,
    required Future<bool> Function() explain,
  }) async {
    if (input.isLocating.value) return;
    input.isLocating.value = true;
    input.locationProblem.value = null;
    final before = input.value.value;
    try {
      final fix = await places.locations.current(explain: explain);
      // A place picked or cleared meanwhile stays.
      if (_isGone(row) || !identical(input.value.value, before)) return;
      final here = fix.place;
      if (here != null) {
        setPlace(input, here, row: row);
        if (fix.isApproximate) input.note.value = LocationTexts.approximate;
      } else if (fix.status != LocationStatus.declined) {
        input.locationProblem.value = fix.status;
      }
    } finally {
      if (!_isGone(row)) input.isLocating.value = false;
    }
  }

  bool _wantsHere(FieldInput input) =>
      input.isNew &&
      input.value.value == null &&
      FormRules.startsHere(input.def);

  /// A field that starts on "here", before it is on screen: filled only when
  /// nothing has to be asked.
  Future<void> _startHere(FieldInput input, {RowInput? row}) async {
    input.isLocating.value = true;
    try {
      final here = await (_here ??= places.locations
          .currentIfAllowed()
          .whenComplete(() => _here = null));
      if (here != null) _putHere(input, here, row);
    } finally {
      if (!_isGone(row)) input.isLocating.value = false;
    }
  }

  /// An empty field that starts on "here" is on screen: when it could not be
  /// filled quietly, the permission is asked for ([explain] first), once for
  /// the whole form. A refusal or a switched-off GPS is said under the field
  /// with Retry or Settings; it never stops a save the form does not require
  /// the place for.
  Future<void> autoLocate(
    FieldInput input, {
    RowInput? row,
    required Future<bool> Function() explain,
  }) async {
    if (input.isHereAsked || !_wantsHere(input)) return;
    input.isHereAsked = true;
    await input.hereRead;
    if (_isGone(row) || !_wantsHere(input)) return;
    input.isLocating.value = true;
    try {
      final fix = await (_asked ??= places.locations.current(explain: explain));
      if (_isGone(row) || !_wantsHere(input)) return;
      final here = fix.place;
      if (here != null) {
        _putHere(input, here, row);
        if (fix.isApproximate) input.note.value = LocationTexts.approximate;
      } else if (fix.status != LocationStatus.declined) {
        input.locationProblem.value = fix.status;
      }
    } finally {
      if (!_isGone(row)) input.isLocating.value = false;
    }
  }

  /// What the form puts in is not the person's change, and a grid row holding
  /// only that is still empty.
  void _putHere(FieldInput input, GeoPlace here, RowInput? row) {
    if (_isGone(row) || input.value.value != null) return;
    final wasDirty = isDirty;
    final value = here.toValue();
    input.value.value = value;
    input.error.value = null;
    input.locationProblem.value = null;
    row?.prefilled[input.def.name] = value;
    _propagate(input, row);
    _scheduleCalc();
    if (!wasDirty) _initial = _snapshot();
    fireAndLog('form_controller', () => _addAddress(input, here, row));
  }

  /// Best effort: a failed lookup leaves the point as it is.
  Future<void> _addAddress(
    FieldInput input,
    GeoPlace place,
    RowInput? row,
  ) async {
    final address = await places.geocoder.addressOf(place);
    if (address == null || _isGone(row)) return;
    final held = GeoPlace.tryParse(input.value.value);
    if (held == null || held.hasAddress || !held.isSamePoint(place)) return;
    final wasDirty = isDirty;
    final next = held.withAddress(address).toValue();
    final isFormsOwn =
        row != null &&
        identical(row.prefilled[input.def.name], input.value.value);
    input.value.value = next;
    if (isFormsOwn) row.prefilled[input.def.name] = next;
    if (!wasDirty) _initial = _snapshot();
  }

  /// Is the form closed, or the row removed?
  bool _isGone(RowInput? row) =>
      _isDisposed ||
      row != null && !grids.values.any((g) => g.rows.contains(row));

  LocationPickerController newPicker(GeoPlace? initial) =>
      LocationPickerController(places: places, initial: initial);

  Future<void> openInMaps(GeoPlace place) async {
    for (final url in FormPlaces.mapLinks(place, defaultTargetPlatform)) {
      if (await places.launcher.openExternal(url)) return;
    }
    AppNotices.show(
      "Couldn't open a maps app.",
      variant: AppNoticeVariant.error,
    );
  }

  Future<void> copyCoordinates(GeoPlace place) async {
    try {
      await Clipboard.setData(ClipboardData(text: place.coordinates));
      AppNotices.show('Coordinates copied');
    } catch (e, st) {
      AppLog.e('form_controller', e, st);
    }
  }

  // ---- payment ----

  void setPayment(
    FieldInput f, {
    String? amount,
    String? method,
    String? status,
    RowInput? row,
  }) {
    final cur = f.value.value is Map ? f.value.value as Map : const {};
    final next = {
      'amount': amount ?? idText(cur['amount']),
      'method': method ?? idText(cur['method']),
      'status':
          status ??
          (idText(cur['status']).isEmpty ? 'pending' : idText(cur['status'])),
    };
    final isBlank =
        idText(next['amount']).isEmpty &&
        idText(next['method']).isEmpty &&
        next['status'] == 'pending';
    setValue(f, isBlank ? null : next, row: row);
  }

  // ---- files ----

  /// Picks a file, checks it the way a chat attachment is checked, and
  /// uploads it. Attaching needs a connection.
  Future<void> addFile(FieldInput f, AttachSource source) async {
    f.error.value = null;
    if (connectivity.state.value != AppConnectivity.online) {
      f.error.value = attachOfflineText;
      return;
    }
    final max = FormRules.maxFiles(f.def);
    if (f.def.isMulti && f.files.length >= max) {
      f.error.value = 'Attach at most $max files.';
      return;
    }
    final PickedAttachment? picked;
    try {
      picked = await files.pick(source);
    } on AttachmentException catch (e) {
      f.error.value = e.message;
      return;
    }
    if (picked == null || _isDisposed) return;
    if (!f.def.isMulti) {
      for (final old in f.files.toList()) {
        old.cancel.cancel();
      }
      f.files.clear();
    }
    final item = FormFileItem(
      name: picked.name,
      size: picked.bytes,
      path: picked.path,
      mime: picked.mime,
    );
    f.files.add(item);
    _syncFiles(f);
    fireAndLog('form_controller', () => _upload(f, item));
  }

  Future<void> _upload(FieldInput f, FormFileItem item) async {
    item.state.value = FormFileState.uploading;
    item.error.value = null;
    item.progress.value = 0;
    try {
      final done = await files.upload(
        PickedAttachment(
          kind: 'file',
          path: item.path ?? '',
          name: item.name,
          mime: item.mime,
          bytes: item.size,
        ),
        onProgress: (p) => item.progress.value = p,
        cancel: item.cancel,
      );
      if (_isDisposed || !f.files.contains(item)) return;
      item.id = done.id;
      item.state.value = FormFileState.done;
    } on AttachmentException catch (e) {
      if (!f.files.contains(item)) return;
      item.error.value = e.message;
      item.state.value = FormFileState.failed;
    }
    _syncFiles(f);
  }

  void retryFile(FieldInput f, FormFileItem item) {
    item.cancel = CancelToken();
    fireAndLog('form_controller', () => _upload(f, item));
  }

  void removeFile(FieldInput f, FormFileItem item) {
    item.cancel.cancel();
    f.files.remove(item);
    f.error.value = null;
    _syncFiles(f);
  }

  /// The ids of the files the server has; what is still uploading is not in
  /// the value yet.
  void _syncFiles(FieldInput f) {
    final ids = [
      for (final i in f.files)
        if (i.id != null && i.state.value == FormFileState.done) i.id!,
    ];
    final next = ids.isEmpty ? null : ids;
    if (!listEquals(f.value.value as List?, next)) {
      f.value.value = next;
      _scheduleCalc();
    }
    if (f.error.value != null && f.files.every((i) => i.error.value == null)) {
      f.error.value = null;
    }
  }

  String? _fileProblem(FieldInput f) {
    if (f.def.type != 'file') return null;
    if (f.files.any((i) => i.state.value == FormFileState.uploading)) {
      return 'Wait for the upload to finish.';
    }
    if (f.files.any((i) => i.state.value == FormFileState.failed)) {
      return "A file didn't upload. Retry it or remove it.";
    }
    return null;
  }

  // ---- filling from a document -----------------------------------------------------

  /// The fields a document may fill, judged on the answers as they are now:
  /// a calculation still waiting is worked out first.
  Future<List<FormFieldDef>> documentFields() async {
    if (_calcTimer?.isActive ?? false) {
      _calcTimer!.cancel();
      await _calc();
    } else {
      await _latestCalc;
    }
    final def = definition;
    if (def == null || _isDisposed) return const [];
    return ocrFillableFields(
      def,
      OcrFillContext(
        isVisible: isVisible,
        isOutOfReach: isOutOfReach,
        convId: launch.convId,
        isEdit: launch.isEdit,
        savedValues: launch.savedValues,
      ),
    );
  }

  /// How long a list of the organisation's names is left before its one
  /// second try during a scan.
  static const documentRetry = Duration(milliseconds: 400);

  /// The choices a scan matched against, by field.
  final _documentChoices = <String, List<FormChoice>>{};

  /// The choices of a list for a scan, from the same loader and cache the
  /// form's own dropdown uses.
  Future<OcrOptions> documentOptions(FormFieldDef f) async {
    final input = fields[f.name];
    final def = definition;
    if (input == null || def == null || _isDisposed) return OcrOptions.failed;
    OcrOptions ready(List<FormChoice> choices) {
      _documentChoices[f.name] = choices;
      return OcrOptions.ready(choices);
    }

    try {
      final asked = FormRules.askedSource(f);
      if (asked != null) {
        final (values, waiting) = _sourceValues(asked);
        if (waiting.isNotEmpty) return OcrOptions.waiting;
        // The loader itself asks a busy server again.
        final rows = await loader.load(
          _requestFor(def, f, asked, values),
          isWanted: () => !_isDisposed,
        );
        return rows.isWaiting ? OcrOptions.waiting : ready(rows.choices);
      }
      if (f.raw['options'] is List || f.source.isEmpty) {
        return ready(ocrOptionsOfDefinition(f).choices);
      }
      if (input.phase.value != OptionsPhase.ready) {
        await loadChoices(input);
        if (input.phase.value == OptionsPhase.error) {
          await Future<void>.delayed(documentRetry);
          if (_isDisposed) return OcrOptions.failed;
          await retryChoices(input);
        }
      }
      final choices = input.choices.value;
      return input.phase.value == OptionsPhase.ready && choices != null
          ? ready(choices)
          : OcrOptions.failed;
    } on OptionsDropped {
      return OcrOptions.failed;
    } on SocketCallError catch (e) {
      AppLog.w('ocr', 'options field=${f.name} code=${e.code}');
      return OcrOptions.failed;
    } catch (e, st) {
      AppLog.e('ocr', e.runtimeType, st, 'options field=${f.name}');
      return OcrOptions.failed;
    }
  }

  /// Values read from a document go in the way typed ones do, in the form's
  /// order, so everything that reads them follows.
  void applyDocument(Map<String, Object> values) {
    if (_isDisposed || isSubmitting.value) return;
    for (final f in definition?.fields ?? const <FormFieldDef>[]) {
      final value = values[f.name];
      final input = fields[f.name];
      if (value == null || input == null) continue;
      // As a choice taken from the menu: its words stay readable.
      for (final c in _documentChoices[f.name] ?? const <FormChoice>[]) {
        if (value == c.value || (value is List && value.contains(c.value))) {
          remember(input, c);
        }
      }
      input.apply(value);
      setValue(input, value);
    }
  }

  String _inWords(FormFieldDef f, Object value) {
    final input = fields[f.name];
    String one(Object? v) {
      final text = idText(v);
      if (f.type == 'date') {
        return FormDates.show(text, isMonthFirst: _isMonthFirst);
      }
      return f.type == 'list' ? input?.labelOf(text) ?? text : text;
    }

    return value is List ? value.map(one).join(', ') : one(value);
  }

  void _rememberMapping(String scope, DocTemplate template) {
    final repository = ocrRepository;
    if (repository == null || scope != repository.scope) return;
    final name = ocrFormName(definition, launch.name);
    fireAndLog('ocr', () => repository.save(name, template));
  }

  // ---- calculations (the form logic runs in FormLogicService) ---------------------

  void _scheduleCalc() {
    _calcTimer?.cancel();
    _calcTimer = Timer(
      calcDelay,
      () => fireAndLog('form_controller', () => _calc()),
    );
  }

  /// The answers as the editor holds them, by field name; a grid is a list
  /// of its rows' cells, every row in place.
  Map<String, dynamic> _values() {
    final out = <String, dynamic>{};
    fields.forEach((name, input) {
      final v = input.value.value;
      if (v != null) out[name] = v;
    });
    for (final g in grids.entries) {
      out[g.key] = [
        for (final r in g.value.rows)
          {
            for (final e in r.fields.entries)
              if (e.value.value.value != null) e.key: e.value.value.value,
          },
      ];
    }
    return out;
  }

  /// Works out every auto value and puts the answers in the locked fields,
  /// then asks which conditions hold. False when the logic could not answer.
  /// A run overtaken by a newer one answers with the newer one's, so a save
  /// never checks the form against conditions that are still being asked.
  Future<bool> _calc() => _latestCalc = _runCalc();

  Future<bool> _runCalc() async {
    final shape = _shape;
    if (shape == null || _isDisposed) return false;
    final run = ++_calcRun;
    final asked = _values();
    final given = shape.toLogic(asked);
    final r = await logic.applyFormCalcs(
      shape.fields,
      shape.gridList,
      given,
      put: _calcPut,
    );
    if (_isDisposed) return false;
    if (run != _calcRun) return _latestCalc!;
    if (!r.isOk) {
      // The conditions are still asked: without an answer every field shows.
      await _updateVisibility();
      return false;
    }
    final res = r.value!;
    final changed = <(FieldInput, RowInput?)>[];
    void put(FieldInput input, Object? v, [RowInput? row]) {
      final t = idText(v);
      final next = t.isEmpty ? null : t;
      if (input.value.value == next) return;
      input.value.value = next;
      changed.add((input, row));
    }

    fields.forEach((name, input) {
      if (!input.def.hasCalc) return;
      if (!input.def.isCalcEditable) return put(input, res[name]);
      // The person's own value is left as typed, also one typed since the
      // logic was asked.
      if (idText(res[name]) == idText(given[name])) return;
      if (input.value.value != asked[name]) return;
      final t = idText(res[name]);
      input.apply(t.isEmpty ? null : t);
      changed.add((input, null));
    });
    for (final g in grids.values) {
      final rows = res[g.section.name];
      if (rows is! List) continue;
      for (var i = 0; i < g.rows.length && i < rows.length; i++) {
        final cells = rows[i];
        if (cells is! Map) continue;
        final row = g.rows[i];
        row.fields.forEach((name, input) {
          if (input.def.hasCalc) put(input, cells[name], row);
        });
      }
    }
    for (final (input, row) in changed) {
      _propagate(input, row);
    }
    return _updateVisibility();
  }

  /// A list the form carries (`tstruct.get`): ready at once, an empty one
  /// included. Only a copy without `options` asks the organisation's lists.
  Future<void> loadChoices(FieldInput f) async {
    if (f.phase.value == OptionsPhase.ready) return;
    final source = f.def.source;
    if (f.def.raw['options'] is List || source.isEmpty) {
      // Names taken from the organisation, read from the copy of the form
      // kept on the phone: marked old while offline, and unusable once that
      // copy is older than two days.
      if (source.isNotEmpty && isOffline) {
        final fetched = definition?.fetchedTs ?? 0;
        if (fetched > 0 &&
            !FormOptionsRepository.isUsableOffline(
              fetched,
              DateTime.now().millisecondsSinceEpoch,
            )) {
          _failList(f, 'Needs a connection to load the choices');
          return;
        }
        f.isStaleChoices.value = true;
      }
      final labels = f.def.raw['optionLabels'];
      final data = f.def.raw['optionData'];
      f.choices.value = [
        for (final o in f.def.options)
          FormChoice(
            o,
            labels is Map && labels[o] != null ? idText(labels[o]) : o,
            raw: data is Map && data[o] is Map
                ? (data[o] as Map).cast<String, dynamic>()
                : null,
          ),
      ];
      f.phase.value = OptionsPhase.ready;
      return;
    }
    final run = ++f.choicesRun;
    f.phase.value = OptionsPhase.loading;
    f.choicesError.value = null;
    final list = await options.choicesFor(source);
    if (_isDisposed || run != f.choicesRun) return;
    if (list == null) {
      _failList(f, "Couldn't load the choices.");
      return;
    }
    f.choices.value = list;
    f.phase.value = OptionsPhase.ready;
  }

  Future<void> retryChoices(FieldInput f) {
    f.phase.value = OptionsPhase.loading;
    f.choicesError.value = null;
    f.isStaleChoices.value = false;
    return loadChoices(f);
  }

  // ---- checking and building --------------------------------------------------------

  String _snapshot() {
    final parts = <String>[
      for (final e in fields.entries)
        '${e.key}=${jsonEncode(e.value.value.value)}',
      for (final g in grids.entries)
        '${g.key}=${jsonEncode([
          for (final r in g.value.rows) [for (final f in r.fields.values) f.value.value],
        ])}',
    ];
    return parts.join('|');
  }

  /// Nobody filled the row in: nothing in it, or only what the form put there.
  /// An auto value does not make a row filled in.
  bool _isRowEmpty(RowInput row) => row.fields.entries.every((e) {
    final f = e.value;
    if (FormRules.isMadeFor(f.def)) return true;
    final v = f.value.value;
    if (!FormRules.isFilled(v)) return true;
    return row.prefilled.containsKey(e.key) &&
        jsonEncode(row.prefilled[e.key]) == jsonEncode(v);
  });

  /// Marks every problem on screen and returns whether there were none. The
  /// rules run on submit only, in the logic, with every field of the form
  /// given (blank when empty).
  Future<bool> validate() async {
    final def = definition;
    final shape = _shape;
    if (def == null || shape == null) return false;
    final logicValues = shape.toLogic(_values());
    final blanksResult = await logic.withBlanks(shape.fieldIds, logicValues);
    if (!blanksResult.isOk) {
      banner.value = "The checks couldn't run. Try again.";
      return false;
    }
    final blanks = blanksResult.value!;
    GlobalKey? first;
    var isEngineDown = false;

    Future<String?> check(
      FormFieldDef f,
      FieldInput state,
      Map<String, dynamic> context,
      Object? logicValue, {
      RowInput? row,
    }) async {
      if (f.isAutoFill) {
        state.error.value = null;
        return null;
      }
      // The chosen record's value is the server's to put in and to judge.
      var message =
          _fileProblem(state) ??
          FormRules.check(
            f,
            state.value.value,
            isRequired:
                isRequiredNow(f, row: row) && !isInheritLocked(f, row: row),
          );
      if (message == null &&
          f.raw['rule'] is Map &&
          FormRules.isFilled(state.value.value)) {
        final r = await logic.fieldRuleError(f.raw, logicValue, context);
        if (r.isOk) {
          message = r.value;
        } else {
          isEngineDown = true;
        }
      }
      state.error.value = message;
      if (message != null) first ??= state.key;
      return message;
    }

    for (final f in def.fields) {
      if (def.isGridSection(f.section)) continue;
      final state = fields[f.name]!;
      if (!isVisible(f)) {
        state.error.value = null;
        continue;
      }
      await check(f, state, blanks, logicValues[f.name]);
    }
    for (final g in grids.values) {
      g.error.value = null;
      final rowsLogic = logicValues[g.section.name] as List? ?? const [];
      for (var i = 0; i < g.rows.length; i++) {
        final row = g.rows[i];
        final isHidden = !isSectionVisible(g.section) || _isRowEmpty(row);
        final cells = i < rowsLogic.length && rowsLogic[i] is Map
            ? (rowsLogic[i] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        final context = {
          ...blanks,
          for (final c in g.columns) c.name: '',
          ...cells,
        };
        for (final c in g.columns) {
          final state = row.fields[c.name]!;
          if (isHidden || !isVisible(c, row: row)) {
            state.error.value = null;
            continue;
          }
          await check(c, state, context, cells[c.name], row: row);
        }
      }
    }
    if (isEngineDown) {
      banner.value = "Some checks couldn't run. Try again.";
      return false;
    }
    scrollTo(first);
    return first == null;
  }

  /// Brings a marked field into view.
  void scrollTo(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx == null) return;
    fireAndLog(
      'form_controller',
      () => Scrollable.ensureVisible(
        ctx,
        alignment: 0.1,
        duration: const Duration(milliseconds: 250),
      ),
    );
  }

  /// What is sent: shown fields, and hidden ones made for the person (calc,
  /// fetch, fill); never an Auto Generate number or an empty value. A grid
  /// sends every row in place (a row nobody filled in is `{}`).
  Map<String, dynamic> buildValues() {
    final def = definition!;
    final out = <String, dynamic>{};
    for (final f in def.fields) {
      if (def.isGridSection(f.section)) continue;
      if (!_isSent(f)) continue;
      final v = FormRules.toSent(f, fields[f.name]!.value.value);
      if (v != null) out[f.name] = v;
    }
    for (final g in grids.values) {
      if (!isSectionVisible(g.section)) continue;
      out[g.section.name] = [for (final row in g.rows) _sentRow(g, row)];
    }
    return out;
  }

  Map<String, dynamic> _sentRow(GridInput g, RowInput row) {
    final cells = <String, dynamic>{};
    if (_isRowEmpty(row)) return cells;
    for (final c in g.columns) {
      if (!_isSent(c, row: row)) continue;
      final v = FormRules.toSent(c, row.fields[c.name]!.value.value);
      if (v != null) cells[c.name] = v;
    }
    return cells;
  }

  // ---- sending -------------------------------------------------------------------------

  /// Checks, sends and waits. The form closes only once the server has said
  /// yes; a second tap while this runs does nothing.
  Future<void> done() async {
    if (isSubmitting.value || hasBlockingField.value) return;
    isSubmitting.value = true;
    _clearBanner();
    try {
      if (store.orgId != _org || store.userId != _user) {
        banner.value = 'You switched enterprise. This form was not sent.';
        return;
      }
      if (!SeedUi.isActive && isOffline) {
        _fail(SubmitOutcome.offlineText);
        return;
      }
      _calcTimer?.cancel();
      if (!await _calc()) {
        banner.value = "The calculations couldn't be worked out. Try again.";
        return;
      }
      if (!await validate()) {
        banner.value ??= 'Check the fields marked in red.';
        return;
      }
      final def = definition!;
      final save = FormSave(
        kind: switch (launch.mode) {
          FormMode.create => FormSaveKind.create,
          FormMode.edit => FormSaveKind.edit,
          FormMode.resubmit => FormSaveKind.resubmit,
        },
        name: launch.name,
        scope: def.scope,
        caption: def.caption,
        values: buildValues(),
        cid: cid,
        chat: chatToSend,
        submissionId: launch.submissionId,
      );
      final tooLarge = launch.isEdit
          ? submissions.editSizeProblem(
              launch.name,
              '${launch.submissionId}',
              save.values,
              cid: cid,
              isResubmit: launch.mode == FormMode.resubmit,
            )
          : submissions.sizeProblem(
              launch.name,
              save.values,
              cid: cid,
              scope: def.scope,
              chat: save.chat,
            );
      if (tooLarge != null) {
        _showTooLarge(tooLarge, save.values);
        return;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await _settle(save, await submissions.send(save));
    } catch (e, st) {
      AppLog.e('form_controller', e, st, 'submit');
      _fail(SubmitOutcome.failedText, isRetryable: true);
    } finally {
      if (!_isClosing && !_isDisposed) isSubmitting.value = false;
    }
  }

  /// The chat refused the record before saving it: the same answers as a new
  /// save with no chat, so with a new `cid`.
  Future<void> saveWithoutPosting() async {
    if (isSubmitting.value) return;
    _isUnposted = true;
    _cid = newCid();
    _unconfirmed = null;
    await done();
  }

  Future<void> _settle(FormSave save, SubmitOutcome outcome) async {
    final sent = jsonEncode(save.values);
    if (outcome.isSaved) {
      final isStale =
          outcome.isDuplicate && _unconfirmed != null && _unconfirmed != sent;
      _isClosing = true;
      await _dropRestored();
      if (_isDisposed) return;
      Get.back<bool>(result: true);
      if (isStale) {
        AppNotices.warning(duplicateChangedText);
      } else if (!save.isCreate) {
        AppNotices.success(
          outcome.isPending ? TicketsTexts.savedWaiting : TicketsTexts.saved,
        );
      }
      if (save.isCreate &&
          launch.legacy == null &&
          FormChatRule.returnsToWorkspace(launch.convId)) {
        fireAndLog(
          'form_controller',
          () async => Get.toNamed(AppRoutes.workspace),
        );
      }
      return;
    }
    if (outcome.status == SubmitStatus.unconfirmed) _unconfirmed ??= sent;
    if (outcome.status == SubmitStatus.sessionEnded) {
      // The sign-in screen may be about to replace this one.
      try {
        await _storeAnswers();
      } catch (e, st) {
        AppLog.e('form_controller', e, st, 'keep after session end');
      }
    }
    if (_isDisposed) return;
    switch (outcome.status) {
      case SubmitStatus.invalid:
        canKeepAnswers = true;
        showServerErrors(outcome.details, message: outcome.message);
      case SubmitStatus.offline:
        _fail(outcome.message);
      case SubmitStatus.refused:
        final isChat = SubmissionRepository.isChatRefused(save, outcome);
        _fail(
          isChat
              ? '${SubmissionRepository.notPostedReason} ${outcome.message}'
              : outcome.message,
          isRetryable: true,
        );
        canSaveUnposted.value = isChat;
        if (outcome.message.contains(_tooManyLists)) {
          _markLists(outcome.message);
        }
      case SubmitStatus.unconfirmed || SubmitStatus.sessionEnded:
        _fail(outcome.message, isRetryable: true);
      case SubmitStatus.saved:
        break;
    }
  }

  void _fail(String message, {bool isRetryable = false}) {
    canKeepAnswers = true;
    problems.clear();
    banner.value = message;
    canRetry.value = isRetryable;
  }

  /// The record is over the 256 KB a request may be: nothing is sent and
  /// nothing is lost; the largest fields say so, and the person cuts them.
  void _showTooLarge(String message, Map<String, dynamic> values) {
    GlobalKey? first;
    for (final t in RecordSize.largest(values, count: 2)) {
      final input = fields[t.key];
      if (input == null) continue;
      input.error.value =
          'Too large to send (${RecordSize.kb(t.bytes)}). Shorten it.';
      first ??= input.key;
    }
    banner.value = message;
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollTo(first));
  }

  static const _tooManyLists = 'different lists of choices';
  static const _notOffered = 'not one of the choices';

  /// A refusal about the record's lists that names no field: said on the
  /// grids whose dropdowns ask for them.
  void _markLists(String message) {
    for (final g in grids.values) {
      if (g.columns.any((c) => FormRules.askedSource(c) != null)) {
        g.error.value = message;
      }
    }
  }

  /// A refused choice: what was kept of that field's lists goes and it is
  /// asked again, and the choice is checked against the new list.
  void _recheck(FieldInput f, RowInput? row) {
    if (FormRules.askedSource(f.def) == null) return;
    loader.drop(launch.name, f.def.name);
    f.mustRefit = true;
    loadSelection(f, row: row, isForced: true);
  }

  /// The server's own refusal, put on the fields it names, all at once, and
  /// listed under the banner: first those the person cannot change (read only,
  /// filled by the form, or not on screen), then the others in the form's
  /// order. The first marked field is scrolled to.
  void showServerErrors(Object? details, {String message = ''}) {
    final def = definition;
    if (def == null) return;
    final errors = FormRules.serverErrors(details);
    final fixed = <(int, FormProblem)>[];
    final open = <(int, FormProblem)>[];
    final marked = <String, GlobalKey>{};
    errors.forEach((key, text) {
      final parts = key.split('.');
      final line = FormRules.describe(def, key, text);
      final at = _orderOf(def, key);
      void mark(GlobalKey target, {required bool isFixed}) {
        marked[key] = target;
        (isFixed ? fixed : open).add((at, FormProblem(line, target)));
      }

      if (parts.length == 1 &&
          fields.containsKey(key) &&
          isVisible(fields[key]!.def)) {
        final input = fields[key]!;
        if (text.contains(_notOffered)) _recheck(input, null);
        input.error.value = text;
        mark(input.key, isFixed: isOutOfReach(input.def));
        return;
      }
      final grid = grids[parts.first];
      if (grid != null && isSectionVisible(grid.section)) {
        if (parts.length == 1) {
          grid.error.value = text;
          mark(grid.key, isFixed: false);
          return;
        }
        final index = parts.length == 3 ? int.tryParse(parts[1]) ?? -1 : -1;
        if (index >= 0 && index < grid.rows.length) {
          final row = grid.rows[index];
          final cell = row.fields[parts[2]];
          if (cell != null && isVisible(cell.def, row: row)) {
            if (text.contains(_notOffered)) _recheck(cell, row);
            cell.error.value = text;
            mark(cell.key, isFixed: isOutOfReach(cell.def, row: row));
            return;
          }
        }
      }
      fixed.add((at, FormProblem(line, null)));
    });
    int byForm((int, FormProblem) a, (int, FormProblem) b) =>
        a.$1.compareTo(b.$1);
    fixed.sort(byForm);
    open.sort(byForm);
    banner.value = errors.isEmpty
        ? (message.isEmpty ? problemsText : message)
        : open.isEmpty
        ? fixedProblemsText
        : problemsText;
    problems.assignAll([for (final (_, p) in fixed.followedBy(open)) p]);
    canRetry.value = false;
    canSaveUnposted.value = false;
    final first = _firstOnScreen(def, marked);
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollTo(first));
  }

  /// Can the person not type into [f]?
  bool isOutOfReach(FormFieldDef f, {RowInput? row}) =>
      isLocked(f, row: row) || f.isAutoFill || f.type == 'autogenerate';

  /// The place of an error key in the form; unknown keys come last.
  int _orderOf(FormDefinition def, String key) {
    final parts = key.split('.');
    final index = def.fields.indexWhere((f) => f.name == parts.last);
    final row = parts.length == 3 ? int.tryParse(parts[1]) ?? 0 : 0;
    return (index < 0 ? def.fields.length : index) + row * 1000;
  }

  GlobalKey? _firstOnScreen(FormDefinition def, Map<String, GlobalKey> marked) {
    for (final section in def.sectionOrder) {
      final grid = grids[section];
      if (grid == null) {
        for (final f in def.fieldsOf(section)) {
          if (marked.containsKey(f.name)) return marked[f.name];
        }
        continue;
      }
      if (marked.containsKey(section)) return marked[section];
      for (var i = 0; i < grid.rows.length; i++) {
        for (final c in grid.columns) {
          final key = marked['$section.$i.${c.name}'];
          if (key != null) return key;
        }
      }
    }
    return null;
  }

  @override
  void onClose() {
    _isDisposed = true;
    ocr?.dispose();
    _calcTimer?.cancel();
    _inheritTimer?.cancel();
    _onlineWorker?.dispose();
    _personWorker?.dispose();
    _reconnectWorker?.dispose();
    scroll.dispose();
    for (final f in fields.values) {
      f.dispose();
    }
    for (final g in grids.values) {
      g.dispose();
    }
    super.onClose();
  }
}
