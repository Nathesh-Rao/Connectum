import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/ocr/ocr_documents.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/forms/forms.dart';
import 'studio_form.dart';

/// "Fill from a document" with no OCR service: an invented document (the
/// sample of section 9 of the contract) goes through the real pipeline, and
/// the mappings are remembered in memory.
class StudioOcr {
  StudioOcr._();

  static const document =
      'Government of India\n'
      'Name  Asha Rao\n'
      'Date of Birth: 04/07/1990\n'
      'Phone: 98860 12345  Email: asha@example.com\n'
      'Address\n'
      '12 MG Road, Bengaluru';

  static const _fields = [
    {
      'name': 'code',
      'caption': 'Employee Code',
      'type': 'text',
      'readOnly': true,
    },
    {'name': 'name', 'caption': 'Name', 'type': 'text'},
    {
      'name': 'dob',
      'caption': 'Date of Birth',
      'type': 'date',
      'defaultNow': false,
    },
    {
      'name': 'phone',
      'caption': 'Phone',
      'type': 'mobile',
      'default': '9000000000',
    },
    {'name': 'email', 'caption': 'Email', 'type': 'email'},
    {
      'name': 'address',
      'caption': 'Address',
      'type': 'text',
      'multiline': true,
    },
    {
      'name': 'team',
      'caption': 'Team',
      'type': 'list',
      'options': ['Design', 'Sales'],
    },
  ];

  static const _unmatched = [
    {'name': 'project', 'caption': 'Project code', 'type': 'text'},
    {'name': 'manager', 'caption': 'Manager', 'type': 'text'},
    {'name': 'budget', 'caption': 'Budget', 'type': 'number'},
  ];

  static FormDefinition definition({bool isUnmatched = false}) =>
      FormDefinition.fromMap('sample_joining', 'admin', {
        'caption': 'Joining form (sample)',
        'fields': isUnmatched ? _unmatched : _fields,
      });

  static FormLaunch launch() => FormLaunch(
    name: 'sample_joining',
    scope: 'admin',
    caption: 'Joining form (sample)',
  );

  static FormController controller(
    FormLaunch launch, {
    SampleOcrRepository? repository,
  }) => StudioForm.controller(
    launch,
    def: definition(),
    ocrRepository: repository ?? SampleOcrRepository(),
    ocrDocuments: SampleOcrDocuments(),
  );

  /// The mapping of section 9, and the address by its place.
  static const _remembered = DocTemplate(
    id: '566202268082213',
    fp: [
      147722168260462,
      508214603349370,
      2822222741181985,
      3956554784009697,
      5467089848907190,
      8470688861590426,
    ],
    map: {
      'name': DocLocator(k: 'cell', l: 508214603349370, r: 1, c: 1),
      'dob': DocLocator(k: 'after', l: 176437001601875, r: 2, c: 0),
      'address': DocLocator(k: 'cell', l: 0, r: 5, c: 0),
    },
  );

  /// A review of the sample over a form that only holds a phone number.
  static OcrReviewController review({
    bool isRemembered = false,
    bool isUnmatched = false,
  }) {
    final def = definition(isUnmatched: isUnmatched);
    const held = {'phone': '9000000000'};
    return OcrReviewController.read(
      form: OcrForm(
        name: () => def.name,
        fillable: () async => def.fields,
        valueOf: (name) => held[name],
        show: (_, value) => '$value',
        apply: (_) {},
        remember: (_, _) {},
      ),
      text: document,
      fields: [
        for (final f in def.fields)
          if (!f.isReadOnly) f,
      ],
      templates: [if (isRemembered) _remembered],
    );
  }
}

/// Reads nothing from anywhere: it answers with the sample text.
class SampleOcrRepository implements OcrRepository {
  SampleOcrRepository({this.delay = const Duration(seconds: 2)});

  final Duration delay;
  final _saved = <String, List<DocTemplate>>{};

  @override
  final isAvailable = true.obs;

  @override
  String get scope => 'sample';

  @override
  void listen() {}

  @override
  Future<bool> refresh({bool isForced = false}) async => true;

  @override
  Future<String> read(
    Uint8List bytes,
    String mime, {
    CancelToken? cancel,
  }) async {
    await Future<void>.delayed(delay);
    if (cancel?.isCancelled ?? false) {
      throw const OcrException(OcrProblem.cancelled);
    }
    return StudioOcr.document;
  }

  @override
  Future<List<DocTemplate>> templates(String tstruct) async =>
      _saved[tstruct] ?? const [];

  @override
  Future<bool> save(String tstruct, DocTemplate template) async {
    if (!OcrRepository.isValid(template)) return false;
    _saved[tstruct] = [
      for (final t in _saved[tstruct] ?? const <DocTemplate>[])
        if (t.id != template.id) t,
      template,
    ];
    return true;
  }
}

/// Opens no camera and no picker: every source gives the same few bytes.
class SampleOcrDocuments implements OcrDocuments {
  @override
  Future<OcrDocument?> pick(OcrSource source) async =>
      OcrDocument(Uint8List(1), 'image/jpeg');

  @override
  Future<OcrDocument> take(String path, {required bool isPhoto}) async =>
      OcrDocument(Uint8List(1), 'image/jpeg');

  @override
  Future<void> discard(String path) async {}
}
