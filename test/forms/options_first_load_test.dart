import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/options_fakes.dart';

/// The "empty the first time" bug: a dropdown whose parent gets its value from
/// the form itself, and a server that says it is busy.
void main() {
  Map<String, dynamic> answer(Map<String, dynamic> args) {
    final city = (args['values'] as Map)['city'];
    return {
      'options': [
        {'value': '$city-1', 'label': '$city one'},
      ],
    };
  }

  final def = formOf({
    'fields': [
      {
        'name': 'city',
        'type': 'text',
        'calc': {'expr': '"Goa"'},
      },
      {
        'name': 'shop',
        'type': 'selection',
        'source': {
          'type': 'datasource',
          'name': 'shops',
          'params': {
            'c': {'field': 'city'},
          },
        },
      },
    ],
  });

  Future<FormController> open(FakeSocket socket) {
    final options = FormOptionsRepository(OptionsDb(), FakeStore(), socket);
    return openForm(def, CalcLogic({'city': 'Goa'}), options: options);
  }

  test('a parent the form fills itself: the list is asked with it', () async {
    final socket = FakeSocket()..goOnline();
    socket.answers['form.options'] = answer;
    final c = await open(socket);
    await settle();
    expect(socket.calls.map((e) => e.args['values']), [
      {'city': 'Goa'},
    ]);
    expect(c.fields['shop']!.choices.value?.single.value, 'Goa-1');
  });

  test('busy is retried, not shown as nothing to choose', () async {
    final socket = FakeSocket()..goOnline();
    var asked = 0;
    socket.answers['form.options'] = (Map<String, dynamic> args) {
      if (asked++ == 0) throw const SocketCallError('busy');
      return answer(args);
    };
    final c = await open(socket);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(c.fields['shop']!.choices.value?.single.value, 'Goa-1');
  });
}
