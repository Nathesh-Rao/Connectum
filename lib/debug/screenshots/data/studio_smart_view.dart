import 'package:dio/dio.dart';

import 'package:connectum/data/attachment_cache.dart';
import 'package:connectum/data/records/record_commands.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/smart_view/sv_prefs.dart';
import 'package:connectum/features/smart_view/smart_view_controller.dart';
import 'studio_clock.dart';
import 'studio_fakes.dart';
import 'studio_feed.dart';
import 'studio_files.dart';
import 'studio_inbox.dart';

/// What Smart View asks of the form submissions: nothing here is opened.
class StudioSubmissions implements SubmissionRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// The structures and records of the Smart View samples, in the shapes the
/// server sends. Fictional throughout.
class StudioSmartData {
  StudioSmartData._();

  static const me = 'maya';

  static Map<String, dynamic> _field(String n, String c, String type) => {
    'name': n,
    'caption': c,
    'type': type,
    'section': null,
  };

  static Map<String, dynamic> _form(
    String name,
    String caption,
    List<Map<String, dynamic>> fields,
    List<String> statuses,
    List<String> finals,
  ) => {
    'name': name,
    'caption': caption,
    'keyField': 'title',
    'owner': me,
    'system': false,
    'canFetch': true,
    'canAdd': true,
    'recordThread': false,
    'fromSheet': false,
    'status': {'field': 'stage', 'statuses': statuses, 'final': finals},
    'fields': fields,
    'sections': <Object>[],
  };

  static const purchase = 'purchase_request';
  static const inspection = 'site_inspection';

  static Map<String, dynamic> sources() => {
    'forms': [
      _form(
        purchase,
        'Purchase request',
        [
          _field('title', 'Item', 'text'),
          _field('vendor', 'Vendor', 'selection'),
          _field('amount', 'Amount', 'number'),
          _field('priority', 'Priority', 'selection'),
          _field('needed_by', 'Needed by', 'date'),
          _field('approved', 'Budget approved', 'toggle'),
          _field('attach', 'Quote', 'file'),
          _field('notes', 'Notes', 'text'),
          _field('stage', 'Stage', 'selection'),
        ],
        ['Draft', 'In review', 'Approved', 'Ordered', 'Delivered', 'Declined'],
        ['Delivered', 'Declined'],
      ),
      _form(
        inspection,
        'Site inspection',
        [
          _field('title', 'Inspection', 'text'),
          _field('site', 'Site', 'selection'),
          _field('inspector', 'Inspector', 'text'),
          _field('date', 'Date', 'date'),
          _field('score', 'Score', 'number'),
          _field('result', 'Result', 'selection'),
          _field('attach', 'Attachments', 'file'),
          _field('stage', 'Stage', 'selection'),
        ],
        ['Scheduled', 'Done', 'Follow up'],
        ['Done'],
      ),
      _form(
        'expense_claim',
        'Expense claim',
        [
          _field('title', 'Description', 'text'),
          _field('amount', 'Amount', 'number'),
          _field('date', 'Date', 'date'),
          _field('stage', 'Stage', 'selection'),
        ],
        ['In review', 'Approved', 'Paid', 'Declined'],
        ['Paid', 'Declined'],
      ),
      _form(
        'incident_report',
        'Incident report',
        [
          _field('title', 'What happened', 'text'),
          _field('severity', 'Severity', 'selection'),
          _field('date', 'Date', 'date'),
          _field('stage', 'Stage', 'selection'),
        ],
        ['Open', 'Investigating', 'Closed'],
        ['Closed'],
      ),
      _form(
        'leave_request',
        'Leave request',
        [
          _field('title', 'Reason', 'text'),
          _field('from', 'From', 'date'),
          _field('days', 'Days', 'number'),
          _field('stage', 'Stage', 'selection'),
        ],
        ['In review', 'Approved', 'Declined'],
        ['Approved', 'Declined'],
      ),
    ],
  };

  static String _day(int d) {
    final t = StudioClock.now.subtract(Duration(days: -d));
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}';
  }

  static Map<String, dynamic> _row(
    int id,
    String form, {
    required int d,
    required int h,
    required int m,
    required Map<String, dynamic> values,
    List<String> files = const [],
    String status = '',
    String by = me,
  }) => {
    'id': id,
    'tstruct': form,
    'by': by,
    'byName': 'Maya Chen',
    'ts': StudioClock.at(h, m, daysAgo: d),
    'holder': by,
    'canEdit': true,
    'labels': <String, dynamic>{},
    'files': files.isEmpty
        ? <String, dynamic>{}
        : {'attach': StudioFiles.infoOf(files)},
    'scope': 'user',
    'status': ?(status.isEmpty ? null : status),
    'values': values,
  };

  /// The records of a structure (the person's own).
  static List<Map<String, dynamic>> rowsOf(String form) {
    switch (form) {
      case purchase:
        const items = [
          (
            '12 site tablets',
            'Northgate Supply',
            18400,
            'High',
            'In review',
            3,
          ),
          (
            'Safety harness set (x8)',
            'Altus Safety',
            2360,
            'Medium',
            'Ordered',
            5,
          ),
          (
            'Pallet wrap, 40 rolls',
            'Pinewood Office',
            612,
            'Medium',
            'Delivered',
            -4,
          ),
          ('Cable drums (5)', 'Northgate Supply', 3150, 'Low', 'Approved', 9),
          (
            'Ready-mix concrete, 6 m3',
            'Harbor Concrete',
            1920,
            'High',
            'Ordered',
            2,
          ),
          ('Label printer ribbons', 'Pinewood Office', 140, 'Low', 'Draft', 14),
          (
            'Scaffold boards (60)',
            'Altus Safety',
            4380,
            'High',
            'In review',
            4,
          ),
          (
            'Welfare cabin hire, 3 months',
            'Harbor Concrete',
            5400,
            'Medium',
            'Approved',
            7,
          ),
          ('First aid refills', 'Altus Safety', 215, 'Low', 'Delivered', -9),
          ('Site signage set', 'Pinewood Office', 780, 'Low', 'Declined', 0),
          (
            'Generator service',
            'Northgate Supply',
            1260,
            'Medium',
            'In review',
            6,
          ),
          (
            'Hi-vis jackets (30)',
            'Altus Safety',
            690,
            'Medium',
            'Delivered',
            -2,
          ),
          (
            'Skip hire, December',
            'Harbor Concrete',
            1480,
            'Medium',
            'Ordered',
            10,
          ),
          (
            'Temporary lighting (12)',
            'Northgate Supply',
            2240,
            'High',
            'Approved',
            1,
          ),
        ];
        return [
          for (final (i, it) in items.indexed)
            _row(
              4830 - i * 3,
              purchase,
              d: i ~/ 2,
              h: 8 + (i * 3) % 9,
              m: (i * 11) % 60,
              status: switch (it.$5) {
                'In review' => 'pending',
                'Approved' || 'Ordered' || 'Delivered' => 'approved',
                'Declined' => 'rejected',
                _ => '',
              },
              files: i % 3 == 0 ? [StudioFiles.pdfId] : const [],
              values: {
                'title': it.$1,
                'vendor': it.$2,
                'amount': it.$3,
                'priority': it.$4,
                'needed_by': _day(it.$6),
                'approved': it.$5 != 'Draft' && it.$5 != 'In review',
                'attach': i % 3 == 0 ? [StudioFiles.pdfId] : <String>[],
                'notes': i % 4 == 0
                    ? 'Quote valid for 30 days. Delivery to gate 2 before 10:00.'
                    : '',
                'stage': it.$5,
              },
            ),
        ];
      case inspection:
        const rows = [
          (
            'Scaffold, Block C',
            'Harbor Street depot',
            'Sofia Marin',
            92,
            'Pass',
            'Done',
          ),
          (
            'Fire exits, depot',
            'Harbor Street depot',
            'Omar Haddad',
            71,
            'Follow up',
            'Follow up',
          ),
          ('Welfare cabin', 'Block C', 'Liam Brooks', 96, 'Pass', 'Done'),
          ('Lifting gear', 'Gate 2', 'Omar Haddad', 88, 'Pass', 'Done'),
          (
            'Waste segregation',
            'Block C',
            'Liam Brooks',
            64,
            'Follow up',
            'Follow up',
          ),
          ('Temporary power', 'Gate 2', 'Sofia Marin', 90, 'Pass', 'Scheduled'),
        ];
        const ids = [
          [StudioFiles.pdfId, StudioFiles.xlsxId, StudioFiles.imageId],
          [StudioFiles.pdfId, StudioFiles.textId],
          [StudioFiles.docxId, StudioFiles.csvId],
          [StudioFiles.zipId],
          [StudioFiles.pptxId, StudioFiles.imageId],
          [StudioFiles.xlsxId],
        ];
        return [
          for (final (i, r) in rows.indexed)
            _row(
              4700 - i * 4,
              inspection,
              d: i,
              h: 9 + i,
              m: 10 + i * 7,
              files: ids[i],
              values: {
                'title': r.$1,
                'site': r.$2,
                'inspector': r.$3,
                'date': _day(-i),
                'score': r.$4,
                'result': r.$5,
                'attach': ids[i],
                'stage': r.$6,
              },
            ),
        ];
      case 'expense_claim':
        return [
          for (var i = 0; i < 6; i++)
            _row(
              4600 - i,
              'expense_claim',
              d: i,
              h: 10,
              m: 5 + i,
              values: {
                'title': const [
                  'Client lunch',
                  'Train fare',
                  'Parking',
                  'Printing',
                  'Taxi to site',
                  'Hotel, one night',
                ][i],
                'amount': const [86.4, 132.5, 24, 18.9, 41, 164][i],
                'date': _day(-i),
                'stage': const [
                  'Paid',
                  'In review',
                  'Approved',
                  'Paid',
                  'In review',
                  'Declined',
                ][i],
              },
            ),
        ];
      case 'incident_report':
        return [
          for (var i = 0; i < 4; i++)
            _row(
              4500 - i,
              'incident_report',
              d: i + 1,
              h: 15,
              m: 20,
              values: {
                'title': const [
                  'Forklift clipped a pallet rack',
                  'Wet floor near loading bay',
                  'Missing scaffold tag, level 3',
                  'Near miss at gate 2',
                ][i],
                'severity': const ['Critical', 'Low', 'High', 'Medium'][i],
                'date': _day(-i - 1),
                'stage': const ['Investigating', 'Closed', 'Open', 'Closed'][i],
              },
            ),
        ];
      default:
        return [
          for (var i = 0; i < 3; i++)
            _row(
              4400 - i,
              'leave_request',
              d: i + 2,
              h: 9,
              m: 30,
              values: {
                'title': const [
                  'Family wedding',
                  'Long weekend',
                  'Medical appointment',
                ][i],
                'from': _day(10 + i),
                'days': const [5, 3, 1][i],
                'stage': const ['In review', 'Declined', 'Approved'][i],
              },
            ),
        ];
    }
  }

  /// Saved views of the Purchase request structure.
  static Map<String, dynamic> views() => {
    'mine': [
      {
        'id': 'v-stage',
        'name': 'By stage',
        'search': '',
        'filters': <Object>[],
        'sort': null,
        'groupBy': ['stage'],
        'hidden': <String>[],
        'order': <String>[],
        'widths': <String, Object>{},
        'kpis': true,
        'charts': true,
      },
      {
        'id': 'v-large',
        'name': 'Largest first',
        'search': '',
        'filters': <Object>[],
        'sort': {'col': 'amount', 'dir': 'desc'},
        'groupBy': <String>[],
        'hidden': <String>[],
        'order': <String>[],
        'widths': <String, Object>{},
        'kpis': true,
        'charts': true,
      },
      {
        'id': 'v-vendor',
        'name': 'By vendor',
        'search': '',
        'filters': <Object>[],
        'sort': null,
        'groupBy': ['vendor'],
        'hidden': <String>[],
        'order': <String>[],
        'widths': <String, Object>{},
        'kpis': true,
        'charts': true,
      },
    ],
    'shared': <Object>[],
    'canPublish': true,
  };
}

/// The real Smart View controller on a socket that answers from
/// [StudioSmartData]; the file repository writes [StudioFiles] instead of
/// downloading.
class StudioSmartRig {
  StudioSmartRig._(this.controller);

  final SmartViewController controller;

  static StudioSmartRig create({
    SvViewMode mode = SvViewMode.cards,
    bool isEmpty = false,
  }) {
    final store = StudioStore();
    final connectivity = StudioConnectivity();
    final socket = StudioSocket(store, connectivity);
    final gate = studioGate();

    socket.routes['ai.enterprise'] = (_) => StudioSmartData.sources();
    socket.routes['submissions.list'] = (args) {
      final rows = isEmpty
          ? <Map<String, dynamic>>[]
          : StudioSmartData.rowsOf('${args['tstruct']}');
      return {
        'submissions': rows,
        'total': rows.length,
        'offset': 0,
        'limit': 500,
        'hasMore': false,
      };
    };
    socket.routes[RecordCmd.mine] = (_) => {
      'submissions': <Object>[],
      'hasMore': false,
      'next': null,
    };
    socket.routes['smartview.views'] = (args) =>
        args['name'] == StudioSmartData.purchase
        ? StudioSmartData.views()
        : {'mine': <Object>[], 'shared': <Object>[], 'canPublish': true};
    socket.routes['records.people'] = (_) => {
      'team': StudioWork.team,
      'sentBy': <String>[],
      'sentTo': <String>[],
    };
    socket.routes['people.cards'] = (args) => {
      'people': {
        for (final u in (args['usernames'] as List? ?? const []))
          if (StudioWork.people[u] case final p?)
            '$u': {'name': p.$1, 'designation': p.$2, 'role': 'member'},
      },
    };

    final conversations = StudioConversations();
    final tickets = TicketRepository(
      socket,
      store,
      conversations,
      gate: gate,
      now: () => StudioClock.now,
    );
    final repo = SmartViewRepository(
      socket,
      store,
      tickets,
      gate: gate,
      now: () => StudioClock.now,
    )..onInit();
    final dio = Dio();
    final files = SvFileRepository(
      dio: dio,
      token: () => 'studio',
      origin: 'https://studio.invalid',
      cache: AttachmentCache(dio),
      onUnauthorized: () {},
      fetcher: StudioFiles.fetch,
    );
    final inbox = InboxRepository(socket, store, gate)..onInit();
    final c = SmartViewController(
      repo: repo,
      tickets: tickets,
      submissions: StudioSubmissions(),
      views: SvSavedViewsRepository(call: repo.gated),
      files: files,
      inbox: inbox,
      prefs: SmartViewPrefs(mode: mode, write: (_) async {}),
      newTicketDetail: (id) => throw UnimplementedError('no detail'),
    );
    c.clock = () => StudioClock.now;
    return StudioSmartRig._(c);
  }

  /// Reads the list and opens [name], as the person would.
  static Future<void> open(SmartViewController c, String name) async {
    c.setActive(true);
    await c.loadList();
    final hit = c.sources.where((s) => s.name == name).firstOrNull;
    if (hit != null) await c.show(hit);
  }
}
