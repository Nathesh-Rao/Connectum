import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/smart_view/sv_columns.dart';
import 'package:connectum/features/smart_view/smart_view.dart';
import 'package:connectum/features/inbox/inbox.dart';
import 'package:connectum/features/smart_view/widgets/sv_record_actions.dart';
import 'package:connectum/features/tickets/tickets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../inbox/inbox_screen_support.dart';

const _send = {'id': 'send', 'label': 'Send', 'enabled': true};
const _status = {'id': 'status', 'label': 'Update status', 'enabled': true};
const _statusOff = {
  'id': 'status',
  'label': 'Update status',
  'enabled': false,
  'why': 'This record is finished.',
};

RecordState _state(List<Map<String, Object>> items) =>
    RecordState.parse({'items': items});

Map<String, dynamic> _request({
  bool canRespond = true,
  String status = 'pending',
}) => {
  'id': 90,
  'type': 'submission',
  'status': status,
  'from': 'rhea',
  'approvers': ['ana'],
  'direction': canRespond ? 'incoming' : 'outgoing',
  'canRespond': canRespond,
  'canReturnToPrevious': false,
  'submissionId': 5,
  'createdTs': 1000,
  'data': {'caption': 'Leave request'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the matrix', () {
    List<String> labels(RecordState? s) => [
      for (final i in RecordCardCommands.items(s)) i.label,
    ];

    test('record actions come from the server, then History', () {
      expect(labels(_state([_send, _status])), [
        'Send',
        'Update status',
        'History',
      ]);
      expect(labels(_state([_status])), ['Update status', 'History']);
      expect(labels(_state([_send])), ['Send', 'History']);
      final off = RecordCardCommands.items(_state([_statusOff])).first;
      expect(off.isEnabled, isFalse);
      expect(
        RecordActionRow.labelOf(off),
        'Update status: This record is finished.',
      );
    });

    test('answers only for a waiting request I may answer', () {
      List<ApprovalAction> of(Map<String, dynamic> raw) {
        final a = ApprovalRules.requestFor(5, [
          Approval.tryParse(raw, viewer: 'ana')!,
        ]);
        return a == null ? const [] : ApprovalRules.actionsFor(a);
      }

      expect(of(_request()), [
        ApprovalAction.accept,
        ApprovalAction.returnIt,
        ApprovalAction.reject,
      ]);
      expect(of(_request(canRespond: false)), isEmpty);
      expect(of(_request(status: 'accepted')), isEmpty);
      expect(of(_request(status: 'rejected')), isEmpty);
      expect(
        ApprovalRules.requestFor(6, [Approval.tryParse(_request())!]),
        isNull,
      );
    });
  });

  group('the state pill', () {
    SvCardData data(String status) => SvCardData(
      title: 'Ticket 5',
      status: status,
      ticketStatus: '',
      number: '5',
      by: 'Rhea',
      submitted: 'today',
      fields: const [],
    );

    for (final (status, isShown) in [
      ('Recorded', false),
      ('Waiting for approval', true),
      ('Approved', true),
      ('Declined', true),
    ]) {
      testWidgets('$status ${isShown ? 'shows' : 'is not drawn'}', (t) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SmartViewCard(
                data: data(status),
                isExpanded: false,
                onToggle: () {},
              ),
            ),
          ),
        );
        expect(find.text(status), isShown ? findsOneWidget : findsNothing);
      });
    }
  });

  group('on a card', () {
    late InboxRig rig;
    late List<int> opened;

    Future<void> show(
      WidgetTester t, {
      List<Map<String, Object>> items = const [_send, _status],
      List<Map<String, dynamic>> requests = const [],
      bool hasStatusFlow = true,
      double width = 400,
      double scale = 1,
    }) async {
      rig = InboxRig();
      addTearDown(rig.dispose);
      opened = [];
      rig.routes['record.actions'] = (_) => {'items': items};
      rig.routes['req.list'] = (_) => {
        'requests': requests,
        'total': requests.length,
      };
      final responder = ApprovalResponder(rig.approvalRepo);
      await t.runAsync(() async {
        await rig.approvalRepo.refresh();
        if (hasStatusFlow) await rig.tickets.ensureMenu(5);
      });
      t.view.physicalSize = Size(width, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SvRecordActions(
                recordId: 5,
                tickets: rig.tickets,
                hasStatusFlow: hasStatusFlow,
                responder: responder,
                detail: () => throw UnimplementedError(),
                openRecord: () => opened.add(5),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
    }

    for (final (width, scale) in [(400.0, 1.0), (320.0, 1.3)]) {
      testWidgets('answers and actions at $width / $scale', (t) async {
        final handle = t.ensureSemantics();
        await show(t, requests: [_request()], width: width, scale: scale);
        expect(find.byType(ApprovalActionBar), findsOneWidget);
        expect(find.byType(RecordActionRow), findsOneWidget);
        for (final label in ['Send', 'Update status', 'History']) {
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
          expect(find.byTooltip(label), findsOneWidget, reason: label);
        }
        for (final label in ['Approve', 'Return', 'Decline']) {
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
        }
        final box = t.getSize(find.byKey(const ValueKey('record-row-history')));
        expect(box.height, greaterThanOrEqualTo(44));
        expect(box.width, greaterThanOrEqualTo(44));
        expect(t.takeException(), isNull);
        handle.dispose();
      });
    }

    testWidgets('History opens the record; an answer opens the sheet', (
      t,
    ) async {
      await show(t, requests: [_request()]);
      await t.tap(find.byKey(const ValueKey('record-row-history')));
      expect(opened, [5]);
      await t.tap(find.byTooltip('Approve'));
      await t.pumpAndSettle();
      expect(find.byType(ApprovalAnswerSheet), findsOneWidget);
    });

    testWidgets('with no action nothing is drawn', (t) async {
      await show(t, items: const []);
      expect(find.byType(RecordActionRow), findsNothing);
      expect(find.byType(ApprovalActionBar), findsNothing);
    });

    testWidgets('a form with no status flow reads and offers nothing', (
      t,
    ) async {
      await show(t, hasStatusFlow: false);
      expect(find.byType(RecordActionRow), findsNothing);
      expect(rig.asked, isNot(contains('record.actions')));
    });
  });
}
