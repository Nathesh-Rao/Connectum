import 'dart:async';

import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/options_loader.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_view.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/form_field_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';
import '../support/options_fakes.dart';

/// `region` outside the grid and `city` in the row are what `shop` reads.
final _grid = formOf({
  'sections': [
    {'name': 'lines', 'caption': 'Lines', 'grid': true},
  ],
  'fields': [
    {'name': 'region', 'caption': 'Region', 'type': 'text'},
    {'name': 'city', 'caption': 'City', 'type': 'text', 'section': 'lines'},
    {
      'name': 'shop',
      'caption': 'Shop',
      'type': 'selection',
      'section': 'lines',
      'source': {
        'type': 'datasource',
        'name': 'shops',
        'params': {
          'r': {'field': 'region'},
          'c': {'field': 'city'},
        },
      },
    },
    {
      'name': 'code',
      'caption': 'Code',
      'type': 'fill',
      'section': 'lines',
      'fillFrom': 'shop',
      'sourceProp': 'code',
    },
  ],
});

Map<String, dynamic> _shops(Map<String, dynamic> args) {
  final city = (args['values'] as Map)['city'];
  return {
    'options': [
      {'value': '$city-1', 'label': '$city one'},
    ],
    'columns': ['id', 'code'],
    'rows': [
      {'id': '$city-1', 'code': 'C-$city'},
    ],
  };
}

void main() {
  late FakeSocket socket;
  late FakeStore store;
  late FormOptionsRepository repo;
  late OptionsLoader loader;

  setUp(() {
    socket = FakeSocket()..goOnline();
    store = FakeStore();
    repo = FormOptionsRepository(OptionsDb(), store, socket);
    loader = OptionsLoader(repo, store, delay: (_) async {});
    socket.answers['form.options'] = _shops;
  });

  Future<FormController> open({FormLaunch? launch}) => openForm(
    _grid,
    CalcLogic(),
    launch: launch,
    options: repo,
    loader: loader,
  );

  FormLaunch saved({String shop = 'Old-9'}) => FormLaunch(
    name: 'f',
    scope: 'user',
    caption: 'F',
    mode: FormMode.edit,
    submissionId: '1',
    savedValues: {
      'region': 'West',
      'lines': [
        {'city': 'Goa', 'shop': shop, 'code': 'C-old'},
      ],
    },
    savedLabels: {'lines.0.shop': 'The old shop'},
  );

  test('nothing is sent while a parent is empty', () async {
    final c = await open();
    final row = c.grids['lines']!.rows.single;
    await settle();
    expect(socket.calls, isEmpty);
    expect(row.fields['shop']!.phase.value, OptionsPhase.waitingForParent);
    expect(row.fields['shop']!.waitingFor, ['Region', 'City']);
    c.setValue(c.fields['region']!, 'West');
    await settle();
    expect(socket.calls, isEmpty);
    expect(row.fields['shop']!.waitingFor, ['City']);
  });

  test('a cell sends the outer values with its own row', () async {
    final c = await open();
    final row = c.grids['lines']!.rows.single;
    c.setValue(c.fields['region']!, 'West');
    c.setValue(row.fields['city']!, 'Goa', row: row);
    await settle();
    expect(socket.calls.single.args['values'], {
      'region': 'West',
      'city': 'Goa',
    });
    expect(row.fields['shop']!.phase.value, OptionsPhase.ready);
  });

  test('added and removed rows reuse the list for the same parents', () async {
    final c = await open();
    final grid = c.grids['lines']!;
    c.setValue(c.fields['region']!, 'West');
    final first = grid.rows.single;
    c.setValue(first.fields['city']!, 'Goa', row: first);
    await settle();
    final second = c.addRow(grid)!;
    c.setValue(second.fields['city']!, 'Goa', row: second);
    expect(second.fields['shop']!.phase.value, OptionsPhase.ready);
    c.grids['lines']!.rows.remove(first);
    final third = c.addRow(grid)!;
    c.setValue(third.fields['city']!, 'Goa', row: third);
    await settle();
    expect(socket.count('form.options'), 1);
    expect(third.fields['shop']!.choices.value, hasLength(1));
  });

  test('a reopened record asks with its row values and keeps it', () async {
    final c = await open(launch: saved());
    await settle();
    final shop = c.grids['lines']!.rows.single.fields['shop']!;
    expect(socket.calls.single.args['values'], {
      'region': 'West',
      'city': 'Goa',
    });
    // The first list for the saved parents never clears the saved value.
    expect(shop.value.value, 'Old-9');
    expect(shop.labelOf('Old-9'), 'The old shop');
    await open(launch: saved());
    await settle();
    expect(socket.count('form.options'), 1);
  });

  test(
    'a child is cleared only after a successful list for new parents',
    () async {
      final c = await open(launch: saved());
      await settle();
      final row = c.grids['lines']!.rows.single;
      final shop = row.fields['shop']!;
      socket.answers['form.options'] = const SocketCallError('busy');
      c.setValue(row.fields['city']!, 'Pune', row: row);
      expect(shop.phase.value, OptionsPhase.loading);
      expect(shop.choices.value, isNull, reason: 'never the old parents list');
      await settle();
      expect(shop.phase.value, OptionsPhase.error);
      expect(shop.value.value, 'Old-9');
      c.setValue(row.fields['city']!, '', row: row);
      expect(shop.phase.value, OptionsPhase.waitingForParent);
      expect(shop.value.value, 'Old-9');
      socket.answers['form.options'] = _shops;
      c.setValue(row.fields['city']!, 'Delhi', row: row);
      await settle();
      expect(shop.value.value, isNull);
      expect(row.fields['code']!.value.value, isNull);
    },
  );

  test('a server that says waiting is not polled and not empty', () async {
    socket.answers['form.options'] = {'waiting': true, 'options': []};
    final c = await open(launch: saved());
    await settle();
    final shop = c.grids['lines']!.rows.single.fields['shop']!;
    expect(shop.phase.value, OptionsPhase.waitingForParent);
    expect(shop.choices.value, isNull);
    expect(shop.value.value, 'Old-9');
    expect(socket.count('form.options'), 1);
  });

  test('Retry after repeated failure', () async {
    socket.answers['form.options'] = const SocketCallError('busy');
    final c = await open(launch: saved());
    await settle();
    final row = c.grids['lines']!.rows.single;
    final shop = row.fields['shop']!;
    expect(shop.phase.value, OptionsPhase.error);
    expect(shop.choicesError.value, 'The server is busy. Try again.');
    expect(socket.count('form.options'), 4);
    socket.answers['form.options'] = _shops;
    c.retrySelection(shop, row: row);
    await settle();
    expect(shop.phase.value, OptionsPhase.ready);
  });

  test(
    'a choice copies its column into the row, and clearing clears',
    () async {
      final c = await open();
      final row = c.grids['lines']!.rows.single;
      c.setValue(c.fields['region']!, 'West');
      c.setValue(row.fields['city']!, 'Goa', row: row);
      await settle();
      final asked = socket.calls.length;
      c.setValue(row.fields['shop']!, 'Goa-1', row: row);
      expect(row.fields['code']!.value.value, 'C-Goa');
      c.setValue(row.fields['shop']!, null, row: row);
      expect(row.fields['code']!.value.value, isNull);
      expect(socket.calls, hasLength(asked));
    },
  );

  test('server refusals land on the right cell and it is asked again', () async {
    final c = await open(launch: saved());
    await settle();
    final shop = c.grids['lines']!.rows.single.fields['shop']!;
    c.showServerErrors({
      'fields': {'lines.0.shop': 'That is not one of the choices on offer.'},
    });
    await settle();
    expect(shop.error.value, 'That is not one of the choices on offer.');
    expect(shop.value.value, isNull);
    expect(socket.count('form.options'), 2);
    const many =
        'This record asks for more than 40 different lists of choices at once.';
    c.showServerErrors({
      'fields': {'lines.0.shop': many},
    });
    expect(shop.error.value, many);
  });

  test('a carried cascade filters on the phone, ignoring case', () async {
    final c = await openForm(
      formOf({
        'fields': [
          {'name': 'dep', 'caption': 'Department', 'type': 'text'},
          {
            'name': 'who',
            'type': 'list',
            'source': 'people',
            'multi': true,
            'dependsOn': {'field': 'dep', 'prop': 'department'},
            'options': ['asha', 'ravi'],
            'optionProps': {
              'asha': ['Ops', 'Sales'],
              'ravi': 'Ops',
            },
          },
        ],
      }),
      CalcLogic(),
      options: repo,
      loader: loader,
    );
    final who = c.fields['who']!;
    expect(c.shownChoices(who), isEmpty);
    expect(c.waitingNamesOf(who), ['Department']);
    c.setValue(c.fields['dep']!, ' ops ');
    expect(c.shownChoices(who)!.map((e) => e.value), ['asha', 'ravi']);
    c.setValue(who, ['asha', 'ravi']);
    c.setValue(c.fields['dep']!, 'sales');
    expect(who.value.value, ['asha']);
    expect(socket.calls, isEmpty);
  });

  test('an empty carried list is "no options", not a lookup', () async {
    final c = await openForm(
      formOf({
        'fields': [
          {'name': 'b', 'type': 'list', 'source': 'branches', 'options': []},
        ],
      }),
      CalcLogic(),
      options: repo,
      loader: loader,
    );
    expect(c.fields['b']!.phase.value, OptionsPhase.ready);
    expect(c.fields['b']!.choices.value, isEmpty);
    expect(socket.calls, isEmpty);
  });

  test('a people list that waits on the form is asked of the server', () async {
    socket.answers['form.options'] = {
      'options': [
        {'value': 'asha', 'label': 'Asha Rao'},
      ],
    };
    final c = await openForm(
      formOf({
        'fields': [
          {'name': 'grade', 'type': 'text'},
          {
            'name': 'who',
            'type': 'list',
            'source': 'people',
            'peopleQuery': {
              'params': {
                'g': {'field': 'grade'},
              },
            },
          },
        ],
      }),
      CalcLogic(),
      options: repo,
      loader: loader,
    );
    final who = c.fields['who']!;
    expect(who.phase.value, OptionsPhase.waitingForParent);
    c.setValue(c.fields['grade']!, 'A');
    await settle();
    expect(socket.calls.single.action, 'form.options');
    c.setValue(who, 'asha');
    expect(who.labelOf('asha'), 'Asha Rao');
    expect(c.buildValues()['who'], 'asha');
  });

  group('fetch', () {
    final def = formOf({
      'fields': [
        {'name': 'item', 'type': 'text'},
        {
          'name': 'price',
          'type': 'text',
          'fetch': {
            'type': 'query',
            'params': {
              'i': {'field': 'item'},
            },
          },
        },
      ],
    });

    Future<FormController> fetching() =>
        openForm(def, CalcLogic(), options: repo, loader: loader);

    setUp(() {
      socket.answers['form.options'] = (Map<String, dynamic> a) {
        final item = (a['values'] as Map)['item'];
        return {
          'options': item == 'none' ? [] : ['$item-price'],
        };
      };
    });

    test('one call after the last change, one row', () async {
      final c = await fetching();
      c.setValue(c.fields['item']!, 'p');
      c.setValue(c.fields['item']!, 'pe');
      c.setValue(c.fields['item']!, 'pen');
      await settle();
      expect(socket.calls.single.args['limit'], 1);
      expect(c.fields['price']!.value.value, 'pen-price');
      c.setValue(c.fields['item']!, 'none');
      await settle();
      expect(c.fields['price']!.value.value, isNull);
    });

    test('a typed value is never overwritten', () async {
      final c = await fetching();
      c.setValue(c.fields['price']!, 'mine');
      c.setValue(c.fields['item']!, 'pen');
      await settle();
      expect(c.fields['price']!.value.value, 'mine');
    });
  });

  group('on screen', () {
    Future<(FormController, String)> pump(
      WidgetTester tester,
      Map<String, dynamic> source, {
      bool allowTyping = false,
    }) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(Get.reset);
      const long = 'A very long caption that wraps on a narrow phone screen';
      final def = formOf({
        'fields': [
          {'name': 'city', 'caption': long, 'type': 'text'},
          {
            'name': 'shop',
            'caption': long,
            'type': 'selection',
            'allowTyping': allowTyping,
            'source': {
              'type': 'datasource',
              ...source,
              'params': {
                'c': {'field': 'city'},
              },
            },
          },
        ],
      });
      final launch = FormLaunch(
        name: 'f',
        scope: 'user',
        caption: 'F',
        mode: FormMode.edit,
        submissionId: '1',
        savedValues: {'city': 'Goa', 'shop': 'old'},
        savedLabels: {'shop': '$long saved'},
      );
      final c = Get.put(
        FormController(
          launch: launch,
          submissions: HarnessSubmissions(def),
          options: repo,
          loader: loader,
          store: store,
          connectivity: FakeConnectivity(),
          logic: CalcLogic(),
          files: FakeFiles(),
        ),
        tag: launch.tag,
      );
      await tester.pumpWidget(
        GetMaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: FormView(launch: launch),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      return (c, '$long saved');
    }

    testWidgets('loading: disabled, the saved value stays', (tester) async {
      final held = Completer<void>();
      socket.held['form.options'] = held.future;
      final (_, label) = await pump(tester, {});
      expect(find.text(label), findsOneWidget);
      expect(find.text('Loading...'), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pump();
      expect(find.text('Done'), findsNothing);
      expect(tester.takeException(), isNull);
      held.complete();
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('failed: the message and Retry, no overflow', (tester) async {
      socket.answers['form.options'] = const SocketCallError(
        'forbidden',
        'You may not read the form behind this field, ask who manages it.',
      );
      final (_, label) = await pump(tester, {});
      expect(find.text(label), findsOneWidget);
      expect(find.byTooltip('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
      socket.answers['form.options'] = {'options': []};
      await tester.ensureVisible(find.byTooltip('Retry'));
      await tester.tap(find.byTooltip('Retry'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('No options'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('allowTyping falls back to a text box', (tester) async {
      socket.answers['form.options'] = const SocketCallError('forbidden');
      final (c, _) = await pump(tester, {}, allowTyping: true);
      final box = find.widgetWithText(TextField, 'old');
      expect(box, findsOneWidget);
      await tester.enterText(box, 'typed');
      await tester.pump(const Duration(seconds: 1));
      expect(c.fields['shop']!.value.value, 'typed');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a cut query list is searched and paged on the server', (
      tester,
    ) async {
      socket.answers['form.options'] = (Map<String, dynamic> a) {
        final search = a['search'] ?? '';
        final offset = a['offset'] ?? 0;
        return {
          'options': ['$search item $offset'],
          'truncated': offset == 0,
        };
      };
      final (c, label) = await pump(tester, {'type': 'query'});
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(
        find.descendant(
          of: find.byType(Overlay),
          matching: find.widgetWithText(TextField, 'Search'),
        ),
        'tea',
      );
      await tester.pump(OptionsLoader.searchDelay);
      await tester.pump(const Duration(seconds: 1));
      expect(socket.calls.last.args['search'], 'tea');
      await tester.tap(find.byTooltip('Load more'));
      await tester.pump(const Duration(seconds: 1));
      expect(socket.calls.last.args['offset'], 1);
      await tester.tap(find.text('tea item 1'));
      await tester.pump(const Duration(seconds: 1));
      expect(c.fields['shop']!.value.value, 'tea item 1');
      expect(find.byType(FormFieldRow), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
