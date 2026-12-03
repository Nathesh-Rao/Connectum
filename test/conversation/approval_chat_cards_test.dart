import 'package:connectum/data/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Approval ap(
  int id, {
  String from = 'rhea',
  String status = Approval.pending,
  bool canRespond = true,
  String? resolvedBy,
  int ts = 1000,
  int? resolvedTs,
  String type = 'submission',
  String caption = 'Leave request',
}) => Approval(
  id: id,
  type: type,
  status: status,
  canRespond: canRespond,
  from: from,
  fromUser: from,
  fromName: 'Rhea Rao',
  caption: caption,
  createdTs: ts,
  resolvedBy: resolvedBy,
  resolvedTs: resolvedTs,
);

void main() {
  group('ApprovalChatCards.forPeer', () {
    test('a waiting request of the peer is a card; others are not', () {
      final cards = ApprovalChatCards.forPeer(
        [ap(1), ap(2, from: 'sam'), ap(3, canRespond: false)],
        me: 'ana',
        peer: 'rhea',
      );
      expect(cards.map((a) => a.id), [1]);
    });

    test('answered between the two shows; dismissed and others do not', () {
      final cards = ApprovalChatCards.forPeer(
        [
          ap(1, status: Approval.accepted, resolvedBy: 'ana', resolvedTs: 5),
          ap(2, status: Approval.ignored, resolvedBy: 'ana', resolvedTs: 6),
          ap(3, status: Approval.rejected, resolvedBy: 'zed', resolvedTs: 7),
          ap(4, from: 'ana', status: Approval.accepted, resolvedBy: 'rhea'),
        ],
        me: 'Ana',
        peer: 'RHEA',
      );
      expect(cards.map((a) => a.id).toSet(), {1, 4});
    });

    test('oldest first and capped at 20 outcomes', () {
      final done = [
        for (var i = 0; i < 25; i++)
          ap(
            i + 10,
            status: Approval.accepted,
            resolvedBy: 'ana',
            resolvedTs: 100 + i,
          ),
      ];
      final cards = ApprovalChatCards.forPeer(
        [...done, ap(1, ts: 50)],
        me: 'ana',
        peer: 'rhea',
      );
      expect(cards.length, 21);
      expect(cards.first.id, 1);
      final stamps = cards.map(ApprovalChatCards.stampOf).toList();
      expect([...stamps]..sort(), stamps);
    });

    test('no me or peer gives nothing', () {
      expect(ApprovalChatCards.forPeer([ap(1)], me: '', peer: 'rhea'), isEmpty);
    });
  });

  group('waitingSenders', () {
    test('counts forms per sender and writes the web preview', () {
      final w = ApprovalChatCards.waitingSenders([
        ap(1),
        ap(2),
        ap(3, from: 'sam', caption: 'Expense'),
        ap(4, type: 'onboarding'),
        ap(5, canRespond: false),
      ]);
      expect(w['rhea']!.count, 2);
      expect(w['rhea']!.preview, 'Leave request waiting for your approval');
      expect(w['sam']!.caption, 'Expense');
      expect(w.length, 2);
    });
  });

  group('conversation row', () {
    const base = Conversation(
      convId: 'dm:rhea',
      kind: 'dm',
      title: 'Rhea',
      unread: 5,
    );

    test('unread never drops below the server number', () {
      final c = base.withWaitingApproval(text: 't', count: 2);
      expect(c.unread, 5);
      expect(c.lastKind, Conversation.kApprovalPreview);
    });

    test('unread rises to the waiting count', () {
      expect(base.withWaitingApproval(text: 't', count: 7).unread, 7);
    });

    test('same events twice give the same row (no duplicates)', () {
      final a = base.withWaitingApproval(text: 't', count: 2);
      final b = base.withWaitingApproval(text: 't', count: 2);
      expect(a, b);
    });
  });

  test('unknown message kind is flagged, known kinds are not', () {
    Message m(String k) => Message(
      msgId: '1',
      convId: 'dm:a',
      sender: 'a',
      isMine: false,
      text: '',
      ts: 1,
      status: MessageStatus.sent,
      kind: k,
    );
    expect(m('chat').isKnownKind, isTrue);
    expect(m('form').isKnownKind, isTrue);
    expect(m('poll').isKnownKind, isFalse);
  });
}
