import 'package:connectum/data/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _reply = MessageAction.reply;
const _forward = MessageAction.forward;
const _copy = MessageAction.copy;
const _link = MessageAction.copyLink;
const _edit = MessageAction.edit;
const _save = MessageAction.save;
const _pin = MessageAction.pin;
const _unread = MessageAction.unread;
const _retry = MessageAction.retry;
const _device = MessageAction.saveToDevice;
const _select = MessageAction.select;
const _delete = MessageAction.delete;

/// A text message I wrote in a direct chat, on the server.
MessageFacts _facts({
  String chat = 'dm',
  bool isMine = true,
  bool isForm = false,
  bool isSettled = true,
  bool isFailed = false,
  bool isDeleted = false,
  bool isUnreadable = false,
  bool hasCopyText = true,
  bool hasLink = true,
  bool hasFiles = false,
  bool canReply = true,
  bool canForward = true,
  bool canEdit = true,
  bool canReact = true,
  bool canDelete = true,
}) => MessageFacts(
  chat: chat,
  isMine: isMine,
  isForm: isForm,
  isSettled: isSettled,
  isFailed: isFailed,
  isDeleted: isDeleted,
  isUnreadable: isUnreadable,
  hasCopyText: hasCopyText,
  hasLink: hasLink,
  hasFiles: hasFiles,
  canReply: canReply,
  canForward: canForward,
  canEdit: canEdit,
  canReact: canReact,
  canDelete: canDelete,
);

List<MessageAction> _all(MessageFacts f) => [
  for (final g in MessageActionRules.groups(f)) ...g,
];

void main() {
  /// docs/message-actions-parity.md, sections 1.2 and 1.3.
  final matrix = <String, (MessageFacts, List<MessageAction>)>{
    'my text in a direct chat': (
      _facts(),
      [_reply, _forward, _copy, _link, _edit, _save, _pin, _select, _delete],
    ),
    'their text in a direct chat': (
      _facts(isMine: false, canEdit: false),
      [_reply, _forward, _copy, _link, _save, _pin, _unread, _select],
    ),
    'their text in a group': (
      _facts(chat: 'group', isMine: false, canEdit: false),
      [_reply, _forward, _copy, _link, _save, _pin, _unread, _select],
    ),
    'the general room has no Pin': (
      _facts(chat: 'global', isMine: false, canEdit: false, canReply: false),
      [_forward, _copy, _link, _save, _unread, _select],
    ),
    'a team chat has no marks and no delete': (
      _facts(
        chat: 'host',
        isMine: false,
        canEdit: false,
        canReply: false,
        canDelete: false,
      ),
      [_forward, _copy, _link, _select],
    ),
    'a note in My Work Space': (
      _facts(chat: 'self', hasLink: false),
      [_reply, _forward, _copy, _edit, _save, _pin, _select, _delete],
    ),
    'a photo with no caption': (
      _facts(hasCopyText: false, canEdit: false, hasFiles: true),
      [_reply, _forward, _link, _save, _pin, _device, _select, _delete],
    ),
    'several files with words can be edited': (
      _facts(hasFiles: true),
      [
        _reply,
        _forward,
        _copy,
        _link,
        _edit,
        _save,
        _pin,
        _device,
        _select,
        _delete,
      ],
    ),
    'their form card: no forward, link, save, pin or delete': (
      _facts(isForm: true, isMine: false),
      [_reply, _copy, _unread, _select],
    ),
    'my form card is never deleted here': (
      _facts(isForm: true),
      [_reply, _copy, _select],
    ),
    'a message I cannot read keeps its pointers only': (
      _facts(isMine: false, isUnreadable: true, canEdit: false, hasFiles: true),
      [_link, _save, _pin, _unread, _select],
    ),
    'still sending': (_facts(isSettled: false), [_copy, _select, _delete]),
    'failed': (
      _facts(isSettled: false, isFailed: true),
      [_retry, _copy, _select, _delete],
    ),
    'deleted': (_facts(isDeleted: true), []),
  };

  for (final MapEntry(:key, :value) in matrix.entries) {
    test(key, () => expect(_all(value.$1), value.$2));
  }

  test('delete is alone in the last group', () {
    expect(MessageActionRules.groups(_facts()).last, [_delete]);
  });

  test('offline changes nothing in the menu: the web offers the same', () {
    // No fact about the connection exists on purpose.
    expect(_all(_facts()), contains(_delete));
  });

  test('reactions: not on a card, a note, a team chat or an unsent one', () {
    bool shows(MessageFacts f) => MessageActionRules.showsReactions(f);
    expect(shows(_facts()), isTrue);
    expect(shows(_facts(chat: 'global')), isTrue);
    expect(shows(_facts(isForm: true)), isFalse);
    expect(shows(_facts(chat: 'self')), isFalse);
    expect(shows(_facts(chat: 'host')), isFalse);
    expect(shows(_facts(isSettled: false)), isFalse);
    expect(shows(_facts(canReact: false)), isFalse);
  });
}
