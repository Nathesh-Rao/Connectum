import 'package:get/get.dart';

import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/home_shell/home_shell_controller.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'package:connectum/features/inbox/inbox_approvals_controller.dart';
import 'package:connectum/features/inbox/inbox_controller.dart';
import 'package:connectum/features/inbox/inbox_views_controller.dart';
import 'studio_clock.dart';
import 'studio_fakes.dart';
import 'studio_feed.dart';

/// What the Inbox reads of the home shell: the tab and three requests.
class StudioShell implements HomeShellController {
  @override
  final tab = HomeTab.inbox.obs;

  @override
  final approvalsRequest = false.obs;

  @override
  final recordRequest = Rxn<int>();

  @override
  final listRequest = false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// The made-up organisation behind the Inbox and Smart View samples: people,
/// forms, records and approval requests. Fictional throughout.
class StudioWork {
  StudioWork._();

  static const me = 'maya';

  /// username -> (name, designation).
  static const people = {
    'maya': ('Maya Chen', 'Operations Lead'),
    'priya': ('Priya Nair', 'Project Manager'),
    'daniel': ('Daniel Okoye', 'Finance Manager'),
    'sofia': ('Sofia Marin', 'Site Supervisor'),
    'liam': ('Liam Brooks', 'Logistics Coordinator'),
    'hana': ('Hana Sato', 'HR Partner'),
    'omar': ('Omar Haddad', 'Safety Officer'),
    'elena': ('Elena Petrova', 'Procurement'),
  };

  static const team = ['priya', 'sofia', 'liam', 'omar'];

  static const structures = {
    'leave_request': {
      'caption': 'Leave request',
      'fields': {
        'title': 'Reason',
        'from': 'From',
        'to': 'To',
        'days': 'Days',
        'stage': 'Stage',
      },
      'status': {
        'field': 'stage',
        'final': ['Approved', 'Declined'],
      },
    },
    'purchase_request': {
      'caption': 'Purchase request',
      'fields': {
        'title': 'Item',
        'vendor': 'Vendor',
        'amount': 'Amount',
        'priority': 'Priority',
        'attach': 'Quote',
        'stage': 'Stage',
      },
      'status': {
        'field': 'stage',
        'final': ['Ordered', 'Declined'],
      },
    },
    'expense_claim': {
      'caption': 'Expense claim',
      'fields': {
        'title': 'Description',
        'amount': 'Amount',
        'date': 'Date',
        'stage': 'Stage',
      },
      'status': {
        'field': 'stage',
        'final': ['Paid', 'Declined'],
      },
    },
    'incident_report': {
      'caption': 'Incident report',
      'fields': {
        'title': 'What happened',
        'site': 'Site',
        'severity': 'Severity',
        'date': 'Date',
        'stage': 'Stage',
      },
      'status': {
        'field': 'stage',
        'final': ['Closed'],
      },
    },
  };

  static int _ts(int d, int h, int m) => StudioClock.at(h, m, daysAgo: d);

  static Map<String, dynamic> _rec(
    int id,
    String form, {
    required String by,
    required String holder,
    required int d,
    required int h,
    required int m,
    required Map<String, dynamic> values,
    String? status,
    Map<String, dynamic>? files,
  }) => {
    'id': id,
    'tstruct': form,
    'by': by,
    'holder': holder,
    'ts': _ts(d, h, m),
    'status': ?status,
    'values': values,
    'files': ?files,
  };

  static const _quote = 'f1a2b3c4d5e6f1a2b3c4d5e6';

  /// The person's own records (Me), newest first.
  static List<Map<String, dynamic>> mine() => [
    _rec(
      4830,
      'purchase_request',
      by: 'maya',
      holder: 'daniel',
      d: 0,
      h: 8,
      m: 52,
      status: 'pending',
      values: {
        'title': '12 site tablets',
        'vendor': 'Northgate Supply',
        'amount': 18400,
        'priority': 'High',
        'attach': [_quote],
        'stage': 'In review',
      },
      files: {
        'attach': [
          {
            'id': _quote,
            'name': 'Northgate quote Q-2291.pdf',
            'mime': 'application/pdf',
            'size': 184320,
          },
        ],
      },
    ),
    _rec(
      4826,
      'leave_request',
      by: 'maya',
      holder: 'hana',
      d: 0,
      h: 7,
      m: 15,
      status: 'pending',
      values: {
        'title': 'Family wedding',
        'from': '2026-12-14',
        'to': '2026-12-18',
        'days': 5,
        'stage': 'In review',
      },
    ),
    _rec(
      4819,
      'incident_report',
      by: 'liam',
      holder: 'maya',
      d: 1,
      h: 16,
      m: 40,
      values: {
        'title': 'Forklift clipped a pallet rack at gate 2',
        'site': 'Harbor Street depot',
        'severity': 'Critical',
        'date': '2026-11-30',
        'stage': 'Investigating',
      },
    ),
    _rec(
      4812,
      'expense_claim',
      by: 'maya',
      holder: 'maya',
      d: 1,
      h: 11,
      m: 5,
      status: 'approved',
      values: {
        'title': 'Client lunch, Northgate review',
        'amount': 86.4,
        'date': '2026-11-27',
        'stage': 'Paid',
      },
    ),
    _rec(
      4805,
      'leave_request',
      by: 'maya',
      holder: 'maya',
      d: 2,
      h: 9,
      m: 30,
      status: 'rejected',
      values: {
        'title': 'Long weekend',
        'from': '2026-12-24',
        'to': '2026-12-28',
        'days': 3,
        'stage': 'Declined',
      },
    ),
    _rec(
      4798,
      'purchase_request',
      by: 'maya',
      holder: 'elena',
      d: 3,
      h: 14,
      m: 10,
      values: {
        'title': 'Safety harness set (x8)',
        'vendor': 'Altus Safety',
        'amount': 2360,
        'priority': 'Medium',
        'stage': 'Ordered',
      },
    ),
    _rec(
      4790,
      'incident_report',
      by: 'maya',
      holder: 'omar',
      d: 4,
      h: 10,
      m: 20,
      values: {
        'title': 'Wet floor near loading bay, no injury',
        'site': 'Harbor Street depot',
        'severity': 'Low',
        'date': '2026-11-27',
        'stage': 'Closed',
      },
    ),
    _rec(
      4783,
      'expense_claim',
      by: 'maya',
      holder: 'daniel',
      d: 5,
      h: 15,
      m: 45,
      values: {
        'title': 'Parking, site visit',
        'amount': 24,
        'date': '2026-11-26',
        'stage': 'Returned',
      },
    ),
    _rec(
      4776,
      'purchase_request',
      by: 'maya',
      holder: 'maya',
      d: 6,
      h: 9,
      m: 5,
      values: {
        'title': 'Label printer ribbons',
        'vendor': 'Pinewood Office',
        'amount': 140,
        'priority': 'Low',
        'stage': 'On hold',
      },
    ),
  ];

  /// The team's records (My Team).
  static List<Map<String, dynamic>> teams() => [
    _rec(
      4829,
      'expense_claim',
      by: 'priya',
      holder: 'daniel',
      d: 0,
      h: 9,
      m: 12,
      status: 'pending',
      values: {
        'title': 'Train fare, Thursday client workshop',
        'amount': 132.5,
        'date': '2026-11-30',
        'stage': 'In review',
      },
    ),
    _rec(
      4824,
      'leave_request',
      by: 'sofia',
      holder: 'hana',
      d: 0,
      h: 8,
      m: 3,
      status: 'pending',
      values: {
        'title': 'Medical appointment',
        'from': '2026-12-03',
        'to': '2026-12-03',
        'days': 1,
        'stage': 'In review',
      },
    ),
    _rec(
      4821,
      'incident_report',
      by: 'omar',
      holder: 'omar',
      d: 1,
      h: 13,
      m: 25,
      values: {
        'title': 'Scaffold tag missing on Block C, level 3',
        'site': 'Block C',
        'severity': 'High',
        'date': '2026-11-30',
        'stage': 'Open',
      },
    ),
    _rec(
      4815,
      'purchase_request',
      by: 'liam',
      holder: 'elena',
      d: 2,
      h: 10,
      m: 40,
      values: {
        'title': 'Pallet wrap, 40 rolls',
        'vendor': 'Pinewood Office',
        'amount': 612,
        'priority': 'Medium',
        'stage': 'Ordered',
      },
    ),
    _rec(
      4808,
      'leave_request',
      by: 'priya',
      holder: 'priya',
      d: 3,
      h: 16,
      m: 0,
      status: 'approved',
      values: {
        'title': 'Conference travel',
        'from': '2026-12-07',
        'to': '2026-12-09',
        'days': 3,
        'stage': 'Approved',
      },
    ),
    _rec(
      4801,
      'expense_claim',
      by: 'sofia',
      holder: 'sofia',
      d: 4,
      h: 12,
      m: 30,
      status: 'rejected',
      values: {
        'title': 'Team dinner, over policy limit',
        'amount': 410,
        'date': '2026-11-25',
        'stage': 'Declined',
      },
    ),
  ];

  /// Many records, for the scroll-density frame.
  static List<Map<String, dynamic>> dense() {
    const forms = [
      'purchase_request',
      'leave_request',
      'expense_claim',
      'incident_report',
    ];
    final out = <Map<String, dynamic>>[...mine(), ...teams()];
    for (var i = 0; i < 24; i++) {
      final form = forms[i % forms.length];
      out.add(
        _rec(
          4700 - i,
          form,
          by: i.isEven ? 'maya' : 'priya',
          holder: i % 3 == 0 ? 'maya' : 'daniel',
          d: 6,
          h: 8 + i % 9,
          m: (i * 7) % 60,
          values: switch (form) {
            'purchase_request' => {
              'title': 'Site supplies batch ${i + 1}',
              'vendor': 'Northgate Supply',
              'amount': 300 + i * 45,
              'stage': 'Open',
            },
            'leave_request' => {
              'title': 'Leave ${i + 1}',
              'from': '2026-12-${10 + i % 15}',
              'days': 1 + i % 4,
              'stage': 'Open',
            },
            'expense_claim' => {
              'title': 'Expense ${i + 1}',
              'amount': 20 + i * 11,
              'date': '2026-11-25',
              'stage': 'Open',
            },
            _ => {
              'title': 'Site note ${i + 1}',
              'site': 'Block C',
              'severity': 'Low',
              'stage': 'Open',
            },
          },
        ),
      );
    }
    return out;
  }

  static Map<String, dynamic> _req(
    int id, {
    required String type,
    required String from,
    required int d,
    required int h,
    required int m,
    String status = 'pending',
    String direction = 'incoming',
    bool canRespond = true,
    String? tstruct,
    Map<String, dynamic> data = const {},
    int? submissionId,
    bool returned = false,
    String? resolvedBy,
    int? resolvedD,
  }) => {
    'id': id,
    'type': type,
    'status': status,
    'from': from,
    'fromName': people[from]?.$1 ?? from,
    'fromUser': from,
    'approvers': direction == 'incoming' ? [me] : ['daniel'],
    'direction': direction,
    'canRespond': canRespond,
    'createdTs': _ts(d, h, m),
    'tstruct': ?tstruct,
    'data': data,
    'submissionId': ?submissionId,
    if (returned) 'returned': true,
    if (resolvedBy != null) ...{
      'resolvedBy': resolvedBy,
      'resolvedByName': people[resolvedBy]?.$1 ?? resolvedBy,
      'resolvedTs': _ts(resolvedD ?? d, h + 1, m),
    },
  };

  static Map<String, dynamic> _summary(List<(String, String)> lines) => {
    'summary': [
      for (final l in lines) {'caption': l.$1, 'value': l.$2},
    ],
  };

  /// Requests as `req.list` sends them (the person is `maya`).
  static List<Map<String, dynamic>> approvals() => [
    _req(
      9102,
      type: 'submission',
      from: 'priya',
      d: 0,
      h: 9,
      m: 19,
      tstruct: 'expense_claim',
      submissionId: 4829,
      data: {
        'caption': 'Expense claim',
        'stage': 1,
        'stages': 2,
        ..._summary([
          ('Description', 'Train fare, Thursday client workshop'),
          ('Amount', '132.50'),
          ('Date', '2026-11-30'),
        ]),
      },
    ),
    _req(
      9101,
      type: 'submission',
      from: 'sofia',
      d: 0,
      h: 8,
      m: 4,
      tstruct: 'leave_request',
      submissionId: 4824,
      data: {
        'caption': 'Leave request',
        'stage': 2,
        'stages': 2,
        ..._summary([
          ('Reason', 'Medical appointment'),
          ('From', '2026-12-03'),
          ('Days', '1'),
        ]),
      },
    ),
    _req(
      9098,
      type: 'membership',
      from: 'elena',
      d: 1,
      h: 17,
      m: 30,
      data: {'message': 'Hi Maya, I would like to join Operations Team.'},
    ),
    _req(
      9094,
      type: 'submission',
      from: 'liam',
      d: 1,
      h: 14,
      m: 2,
      tstruct: 'purchase_request',
      submissionId: 4815,
      data: {
        'caption': 'Purchase request',
        'stage': 1,
        'stages': 2,
        ..._summary([
          ('Item', 'Pallet wrap, 40 rolls'),
          ('Amount', '612'),
          ('Priority', 'Medium'),
        ]),
      },
    ),
    _req(
      9087,
      type: 'submission',
      from: 'omar',
      d: 2,
      h: 10,
      m: 12,
      status: 'accepted',
      canRespond: false,
      tstruct: 'incident_report',
      submissionId: 4821,
      resolvedBy: 'maya',
      data: {
        'caption': 'Incident report',
        ..._summary([
          ('What happened', 'Scaffold tag missing on Block C, level 3'),
          ('Severity', 'High'),
        ]),
      },
    ),
    _req(
      9080,
      type: 'submission',
      from: 'maya',
      d: 2,
      h: 9,
      m: 30,
      status: 'rejected',
      direction: 'outgoing',
      canRespond: false,
      tstruct: 'leave_request',
      submissionId: 4805,
      resolvedBy: 'hana',
      data: {
        'caption': 'Leave request',
        'reason': 'Peak week on site, please pick other dates.',
        ..._summary([('Reason', 'Long weekend'), ('Days', '3')]),
      },
    ),
    _req(
      9076,
      type: 'submission',
      from: 'maya',
      d: 3,
      h: 15,
      m: 45,
      status: 'rejected',
      direction: 'outgoing',
      canRespond: false,
      tstruct: 'expense_claim',
      submissionId: 4783,
      returned: true,
      resolvedBy: 'daniel',
      data: {
        'caption': 'Expense claim',
        'reason': 'Please attach the parking receipt.',
        ..._summary([('Description', 'Parking, site visit'), ('Amount', '24')]),
      },
    ),
    _req(
      9070,
      type: 'submission',
      from: 'maya',
      d: 4,
      h: 11,
      m: 5,
      status: 'accepted',
      direction: 'outgoing',
      canRespond: false,
      tstruct: 'expense_claim',
      submissionId: 4812,
      resolvedBy: 'daniel',
      data: {
        'caption': 'Expense claim',
        ..._summary([
          ('Description', 'Client lunch, Northgate review'),
          ('Amount', '86.40'),
        ]),
      },
    ),
  ];
}

/// Which data the Inbox shows.
enum StudioInboxData { normal, empty, dense }

/// The real Inbox controller on a socket that answers from [StudioWork]. The
/// same repositories as the app; only the socket is replaced.
class StudioInboxRig {
  StudioInboxRig._(this.controller);

  final InboxController controller;

  static StudioInboxRig create({
    StudioInboxData data = StudioInboxData.normal,
    InboxScope scope = InboxScope.me,
    int tab = 0,
    bool hasTeam = true,
  }) {
    final store = StudioStore();
    final connectivity = StudioConnectivity();
    final socket = StudioSocket(store, connectivity);
    final gate = studioGate();
    final isEmpty = data == StudioInboxData.empty;

    List<Map<String, dynamic>> recordsFor(Map<String, dynamic> args) {
      if (isEmpty) return const [];
      final all = data == StudioInboxData.dense ? StudioWork.dense() : null;
      final scopes = (args['scope'] as List?)?.cast<String>() ?? const [];
      final wantsTeam = scopes.contains('team') && !scopes.contains('me');
      var rows = all ?? (wantsTeam ? StudioWork.teams() : StudioWork.mine());
      final forms = (args['forms'] as List?)?.cast<String>() ?? const [];
      if (forms.isNotEmpty) {
        rows = [
          for (final r in rows)
            if (forms.contains(r['tstruct'])) r,
        ];
      }
      return rows;
    }

    socket.routes['records.query'] = (args) {
      final rows = recordsFor(args);
      return {
        'submissions': rows,
        'structures': StudioWork.structures,
        'total': rows.length,
        'hasMore': false,
        'capped': false,
      };
    };
    socket.routes['records.counts'] = (_) => {
      'me': isEmpty ? 0 : StudioWork.mine().length,
      'team': isEmpty ? 0 : StudioWork.teams().length,
      'all': isEmpty ? 0 : StudioWork.dense().length,
      'reports': hasTeam ? StudioWork.team.length : 0,
      'cap': 1000,
    };
    socket.routes['records.people'] = (_) => {
      'team': StudioWork.team,
      'sentBy': ['daniel', 'hana', 'elena'],
      'sentTo': ['daniel', 'hana', 'elena'],
    };
    socket.routes['people.cards'] = (args) => {
      'people': {
        for (final u in (args['usernames'] as List? ?? const []))
          if (StudioWork.people[u] case final p?)
            '$u': {'name': p.$1, 'designation': p.$2, 'role': 'member'},
      },
    };
    socket.routes['inbox.views.get'] = (_) => {
      'views': [
        {
          'name': 'Weekly review',
          'view': <String, dynamic>{},
          'savedTs': StudioClock.at(8, 0, daysAgo: 3),
        },
      ],
      'default': null,
    };
    socket.routes['req.list'] = (args) => {
      'requests': isEmpty ? const [] : StudioWork.approvals(),
      'total': isEmpty ? 0 : StudioWork.approvals().length,
      'hasMore': false,
    };

    final feed = StudioFeed(socket, store, const []);
    final inbox = InboxRepository(socket, store, gate)..onInit();
    final views = InboxViewsRepository(socket, store, gate)..onInit();
    final conversations = StudioConversations();
    final tickets = TicketRepository(
      socket,
      store,
      conversations,
      gate: gate,
      now: () => StudioClock.now,
    );
    final smart = SmartViewRepository(
      socket,
      store,
      tickets,
      gate: gate,
      now: () => StudioClock.now,
    );
    final approvalRepo = ApprovalRepository(socket, store, feed, gate: gate)
      ..onInit();
    final shell = StudioShell()..tab.value = HomeTab.inbox;
    final c = InboxController(
      inbox: inbox,
      tickets: tickets,
      store: store,
      connectivity: connectivity,
      shell: shell,
      newTicketDetail: (id) => throw UnimplementedError('no detail'),
      fieldKinds: InboxFieldKinds(smart),
      views: InboxViews(repo: views, connectivity: connectivity),
      approvals: InboxApprovals(
        approvals: approvalRepo,
        inbox: inbox,
        connectivity: connectivity,
        me: StudioWork.me,
        now: () => StudioClock.now,
      ),
      now: () => StudioClock.now,
    );
    c.scope.value = scope;
    c.tabIndex.value = tab;
    return StudioInboxRig._(c);
  }
}
