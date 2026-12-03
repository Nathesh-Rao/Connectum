import 'package:flutter/material.dart';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../data/studio_clock.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

/// The approval flow in a chat, seen by the approver (Liam Brooks): a pending
/// request with its buttons, approved, returned with a comment, declined, a
/// plain form submission, a ticket with its status, and his own declined
/// claim with the author's pencil.
class ChatApprovalsScene extends StatelessWidget {
  const ChatApprovalsScene({super.key});

  static const _me = StudioPeople.liam;

  static FormEntry _e(String caption, String text) =>
      FormEntry(name: caption.toLowerCase(), caption: caption, text: text);

  static const _approve = [
    RecordActionItem(id: 'status', label: 'Approve'),
    RecordActionItem(id: 'status', label: 'Return'),
    RecordActionItem(id: 'status', label: 'Reject'),
  ];

  static RecordLive _live(
    String status, {
    String holder = '',
    String initiator = '',
    bool isFinal = false,
    int? completion,
    String lastBy = '',
    String lastRemarks = '',
    int? lastTs,
  }) => RecordLive(
    status: status,
    holder: holder,
    initiator: initiator,
    isFinal: isFinal,
    completion: completion,
    lastBy: lastBy,
    lastRemarks: lastRemarks,
    lastTs: lastTs ?? 0,
    isKnown: true,
  );

  static StudioThread thread() {
    final b = ThreadBuilder(
      convId: 'group:finance-approvals',
      me: _me,
      people: const MentionPeople(
        me: 'liam',
        names: {
          'liam': StudioPeople.liam,
          'maya': StudioPeople.me,
          'daniel': StudioPeople.daniel,
          'hana': StudioPeople.hana,
          'sofia': StudioPeople.sofia,
          'priya': StudioPeople.priya,
        },
      ),
    );
    b.day(1);
    b.form(
      '201',
      StudioPeople.daniel,
      StudioForm(
        isSent: false,
        hasRecord: true,
        data: FormCardData(
          id: '2038',
          caption: 'Purchase request',
          structure: 'purchase_request',
          scope: 'user',
          by: StudioPeople.daniel,
          ts: StudioClock.at(10, 5, daysAgo: 1),
          status: 'approved',
          entries: [
            _e('Item', 'Label printer, 2 units'),
            _e('Supplier', 'Northgate Office Supply'),
            _e('Amount', '640.00'),
            _e('Needed by', '4 Dec 2026'),
          ],
        ),
        live: _live(
          'Approved',
          holder: 'daniel',
          initiator: 'daniel',
          isFinal: true,
          lastBy: 'liam',
          lastRemarks: 'Approved within the Q4 budget.',
          lastTs: StudioClock.at(11, 20, daysAgo: 1),
        ),
      ),
      10,
      5,
      daysAgo: 1,
    );
    b.msg(
      '202',
      _me,
      'Approved, Daniel. Order it today.',
      11,
      22,
      daysAgo: 1,
      status: MessageStatus.sent,
    );
    b.form(
      '203',
      StudioPeople.hana,
      StudioForm(
        isSent: false,
        hasRecord: true,
        data: FormCardData(
          id: '1187',
          caption: 'Leave request',
          structure: 'leave_request',
          scope: 'user',
          by: StudioPeople.hana,
          ts: StudioClock.at(14, 10, daysAgo: 1),
          status: 'returned',
          entries: [
            _e('Type', 'Annual leave'),
            _e('From', '21 Dec 2026'),
            _e('To', '31 Dec 2026'),
            _e('Days', '7'),
          ],
        ),
        live: _live(
          'Returned',
          holder: 'hana',
          initiator: 'hana',
          lastBy: 'liam',
          lastRemarks: 'Please add who covers the front desk on 28 and 29 Dec.',
          lastTs: StudioClock.at(15, 2, daysAgo: 1),
        ),
      ),
      14,
      10,
      daysAgo: 1,
      reactions: [react('👍', 1)],
    );
    b.form(
      '204',
      StudioPeople.sofia,
      StudioForm(
        isSent: false,
        hasRecord: true,
        data: FormCardData(
          id: '912',
          caption: 'Expense claim',
          structure: 'expense_claim',
          scope: 'user',
          by: StudioPeople.sofia,
          ts: StudioClock.at(16, 30, daysAgo: 1),
          status: 'rejected',
          entries: [
            _e('Category', 'Travel'),
            _e('Amount', '212.50'),
            _e('Receipt', 'Missing'),
          ],
        ),
        live: _live(
          'Rejected',
          holder: 'sofia',
          initiator: 'sofia',
          isFinal: true,
          lastBy: 'liam',
          lastRemarks: 'No receipt attached.',
          lastTs: StudioClock.at(16, 48, daysAgo: 1),
        ),
      ),
      16,
      30,
      daysAgo: 1,
    );
    b.day(0);
    b.form(
      '205',
      _me,
      StudioForm(
        isSent: true,
        onEdit: true,
        hasRecord: true,
        data: FormCardData(
          id: '2055',
          caption: 'Expense claim',
          structure: 'expense_claim',
          scope: 'user',
          by: _me,
          ts: StudioClock.at(8, 30),
          status: 'rejected',
          canResubmit: true,
          entries: [
            _e('Category', 'Client lunch'),
            _e('Amount', '86.40'),
            _e('Receipt', 'receipt-0412.pdf'),
          ],
        ),
        live: _live(
          'Declined',
          holder: 'liam',
          initiator: 'liam',
          lastBy: 'priya',
          lastRemarks: 'Over the meal limit. Fix the amount and send again.',
          lastTs: StudioClock.at(9, 5),
        ),
        status: MessageStatus.sent,
      ),
      8,
      30,
    );
    b.form(
      '206',
      StudioPeople.me,
      StudioForm(
        isSent: false,
        hasRecord: false,
        data: FormCardData(
          id: '2061',
          caption: 'Site visit request',
          structure: 'site_visit',
          scope: 'user',
          by: StudioPeople.me,
          ts: StudioClock.at(9, 0),
          entries: [
            _e('Site', 'Harbor Street, level 2'),
            _e('Date', 'Thu 3 Dec 2026, 10:00'),
            _e('Visitors', '3'),
            _e('PPE needed', 'Yes'),
          ],
        ),
      ),
      9,
      0,
    );
    b.form(
      '207',
      StudioPeople.daniel,
      StudioForm(
        isSent: false,
        hasRecord: true,
        data: FormCardData(
          id: '318',
          caption: 'IT ticket',
          structure: 'it_ticket',
          scope: 'user',
          by: StudioPeople.daniel,
          ts: StudioClock.at(9, 18),
          status: 'in progress',
          entries: [
            _e('Subject', 'Laptop charger replacement'),
            _e('Priority', 'High'),
            _e('Assigned to', 'Hana Sato'),
            _e('Location', 'Head office, 3rd floor'),
          ],
        ),
        live: _live(
          'In progress',
          holder: 'hana',
          initiator: 'daniel',
          completion: 60,
          lastBy: 'hana',
          lastRemarks: 'Part ordered, arrives tomorrow.',
          lastTs: StudioClock.at(9, 30),
        ),
      ),
      9,
      18,
    );
    b.form(
      '208',
      StudioPeople.me,
      StudioForm(
        isSent: false,
        hasRecord: true,
        data: FormCardData(
          id: '2041',
          caption: 'Purchase request',
          structure: 'purchase_request',
          scope: 'user',
          by: StudioPeople.me,
          ts: StudioClock.at(9, 36),
          status: 'pending',
          entries: [
            _e('Item', 'Standing desks, walnut, 12 units'),
            _e('Supplier', 'Harlow Furniture'),
            _e('Amount', '7,860.00'),
            _e('Needed by', '15 Jan 2027'),
            _e('Cost centre', 'Operations'),
          ],
        ),
        live: _live(
          'Pending approval',
          holder: 'liam',
          initiator: 'maya',
          lastBy: 'maya',
          lastTs: StudioClock.at(9, 36),
        ),
        actions: _approve,
      ),
      9,
      36,
    );
    b.msg(
      '209',
      StudioPeople.me,
      '@liam this one is waiting for you, quotes are attached to the record.',
      9,
      39,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: thread(),
    title: 'Finance Approvals',
    avatar: conversationAvatarFor(
      const Conversation(
        convId: 'group:finance-approvals',
        kind: 'group',
        title: 'Finance Approvals',
      ),
    ),
    status: '5 members',
  );
}
