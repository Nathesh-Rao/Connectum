import 'package:connectum/data/models/form_card.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/data/models/ticket.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/smart_view/models/sv_source.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';

FormCardData _card(String by, {String? status, bool canResubmit = false}) =>
    FormCardData(
      id: '12',
      caption: 'Punch in',
      structure: 'punch',
      scope: 'user',
      by: by,
      ts: 1,
      entries: const [],
      status: status,
      canResubmit: canResubmit,
    );

FormDefinition _form({
  bool canEdit = true,
  bool canDelete = true,
  String owner = 'boss',
}) => FormDefinition.fromMap('punch', 'user', {
  'caption': 'Punch in',
  if (owner.isNotEmpty) 'owner': owner,
  if (!canEdit) 'creatorCanEdit': false,
  if (!canDelete) 'creatorCanDelete': false,
});

void main() {
  // Persons: the author (alex), the form's owner on a record they made, the
  // owner on alex's record, an administrator who is not the owner (adm), and
  // a form made in the admin builder (no owner).
  group('Edit and Delete on a card, for every pair of switches', () {
    for (final edit in [true, false]) {
      for (final del in [true, false]) {
        group('creatorCanEdit $edit, creatorCanDelete $del', () {
          final f = _form(canEdit: edit, canDelete: del);

          test('the author', () {
            expect(_card('alex').canEdit('alex', form: f), edit);
            expect(_card('alex').canDelete('alex', form: f), del);
          });

          test(
            'the owner on a record they made: held by Edit, Delete kept',
            () {
              expect(_card('boss').canEdit('boss', form: f), edit);
              expect(_card('boss').canDelete('boss', form: f), isTrue);
            },
          );

          test("the owner on someone else's record", () {
            // Edit is the author's own screen: never offered on another's
            // card, with or without the switch. Delete is the owner's.
            expect(_card('alex').canEdit('boss', form: f), isFalse);
            expect(_card('alex').canDelete('boss', form: f), isTrue);
          });

          test("an administrator who is not the owner, on alex's record", () {
            expect(_card('alex').canEdit('adm', form: f), isFalse);
            expect(_card('alex').canDelete('adm', form: f), isFalse);
          });

          test('a form with no owner', () {
            final none = _form(canEdit: edit, canDelete: del, owner: '');
            expect(_card('alex').canEdit('alex', form: none), edit);
            expect(_card('alex').canDelete('alex', form: none), del);
            // With Delete off nobody is offered it, an administrator included.
            expect(_card('alex').canDelete('adm', form: none), isFalse);
            expect(_card('alex').canDelete('', form: none), isFalse);
          });
        });
      }
    }

    test(
      'no definition stored: the card keeps what it had (server decides)',
      () {
        expect(_card('alex').canEdit('alex'), isTrue);
        expect(_card('alex').canDelete('alex'), isTrue);
        expect(_card('alex').canDelete('boss'), isFalse);
      },
    );

    test('the approval lock still wins over both switches', () {
      final f = _form(owner: 'alex');
      expect(
        _card('alex', status: 'pending').canEdit('alex', form: f),
        isFalse,
      );
      expect(
        _card('alex', status: 'pending').canDelete('alex', form: f),
        isFalse,
      );
      expect(
        _card('alex', status: 'approved').canDelete('alex', form: f),
        isFalse,
      );
    });
  });

  group('"Fix and send again" stays with the switch off', () {
    final off = _form(canEdit: false);

    test('a declined card the approver allowed to be sent again', () {
      final c = _card('alex', status: 'rejected', canResubmit: true);
      expect(c.canFix('alex'), isTrue);
      expect(c.canEdit('alex', form: off), isFalse);
    });

    test('a declined card with no "send again" has neither', () {
      final c = _card('alex', status: 'rejected');
      expect(c.canFix('alex'), isFalse);
      expect(c.canEdit('alex', form: off), isFalse);
    });

    test("someone else's declined card is nobody's to fix", () {
      expect(
        _card('alex', status: 'rejected', canResubmit: true).canFix('boss'),
        isFalse,
      );
    });
  });

  group('how the switch arrives', () {
    test('a structures entry keeps it only when false, with the owner', () {
      final off = FormDefinition.captionsJson({
        'caption': 'Punch in',
        'fields': {'a': 'A'},
        'creatorCanEdit': false,
        'owner': 'boss',
      });
      final d = FormDefinition.parse('punch', 'user', off);
      expect(d.creatorCanEdit, isFalse);
      expect(d.creatorCanDelete, isTrue);
      expect(d.isOwner('Boss'), isTrue);
      final on = FormDefinition.captionsJson({'caption': 'Punch in'});
      expect(FormDefinition.parse('punch', 'user', on).creatorCanEdit, isTrue);
    });

    test('both off are both kept', () {
      final d = FormDefinition.parse(
        'punch',
        'user',
        FormDefinition.captionsJson({
          'creatorCanEdit': false,
          'creatorCanDelete': false,
          'owner': 'boss',
        }),
      );
      expect(d.creatorCanEdit, isFalse);
      expect(d.creatorCanDelete, isFalse);
    });

    test('a value that is not false means on', () {
      expect(
        FormDefinition.fromMap('p', 'user', {
          'creatorCanEdit': 'false',
        }).creatorCanEdit,
        isTrue,
      );
    });

    test('a Smart View source and a record form read it', () {
      expect(SvSource.tryParse({'name': 'a'})!.creatorCanEdit, isTrue);
      expect(
        SvSource.tryParse({
          'name': 'a',
          'creatorCanEdit': false,
        })!.creatorCanEdit,
        isFalse,
      );
      expect(
        SvSource.tryParse({
          'name': 'a',
          'creatorCanEdit': false,
        })!.form.creatorCanEdit,
        isFalse,
      );
      expect(
        TicketForm.tryParse('a', {
          'caption': 'A',
          'creatorCanEdit': false,
        })!.creatorCanEdit,
        isFalse,
      );
    });

    test('submission.get carries canEdit; records.mine rows carry none', () {
      Ticket? parse(Map<String, dynamic> extra) => Ticket.tryParse({
        'id': 5,
        'by': 'alex',
        'tstruct': 'punch',
        ...extra,
      }, const {});
      expect(parse({'canEdit': false})!.canEdit, isFalse);
      expect(parse({'canEdit': true})!.canEdit, isTrue);
      expect(parse({})!.canEdit, isNull);
      expect(parse({'canEdit': 'false'})!.canEdit, isNull);
    });
  });

  group('the server refusal is shown in its own words', () {
    const words =
        "Records of this form can't be edited by the person who "
        'created them.';

    test('an edit or resubmit refused with forbidden', () {
      expect(
        SubmissionRepository.plainReason(
          const SocketCallError('forbidden', words),
          isEdit: true,
        ),
        words,
      );
    });

    test('a new record keeps the plain sentence; no words keep it too', () {
      expect(
        SubmissionRepository.plainReason(
          const SocketCallError('forbidden', words),
        ),
        "You can't use this form.",
      );
      expect(
        SubmissionRepository.plainReason(
          const SocketCallError('forbidden'),
          isEdit: true,
        ),
        "You can't use this form.",
      );
    });
  });
}
