import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/form_option.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/features/forms/forms_picker_controller.dart';
import 'package:connectum/features/forms/widgets/form_option_tiles.dart';
import 'package:connectum/features/forms/widgets/forms_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Options implements FormOptionsRepository {
  @override
  final options = <FormOption>[].obs;
  @override
  final categories = <String, FormCategory>{}.obs;
  @override
  final recents = <FormRecent>[].obs;
  @override
  final isLoaded = true.obs;
  @override
  final hasError = false.obs;
  int refreshed = 0;
  @override
  Future<void> refresh() async => refreshed++;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Connectivity implements ConnectivityService {
  @override
  final state = AppConnectivity.online.obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Controller extends FormsPickerController {
  _Controller(_Options repo)
    : super(options: repo, connectivity: _Connectivity(), shell: null);

  final opened = <String>[];
  int submissions = 0;

  @override
  void open(FormOption option) => opened.add(option.caption);

  @override
  void openMySubmissions() => submissions++;
}

FormOption _opt(String caption, {String type = 'data_input'}) => FormOption(
  id: caption,
  caption: caption,
  type: type,
  target: caption.toLowerCase().replaceAll(' ', '_'),
  targetScope: 'user',
  category: '',
  order: 0,
);

FormRecent _recent(String name) =>
    FormRecent(name: name, scope: 'user', caption: name);

const _nine = [
  'Punch In',
  'Punch Out',
  'Leave Request',
  'Regularize Attendance',
  'Work from Home',
  'Ticket',
  'Expense Claim',
  'Travel Request',
  'Visitor Pass',
];

/// A usual phone, and a narrow one with large text.
const _screens = [(width: 390.0, scale: 1.0), (width: 320.0, scale: 1.3)];

Future<_Controller> _open(
  WidgetTester tester, {
  List<FormOption>? list,
  List<FormRecent> recents = const [],
  void Function(_Options repo)? set,
  double width = 390,
  double scale = 1,
  double height = 900,
  EdgeInsets padding = EdgeInsets.zero,
  bool isSettled = true,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Options()
    ..options.assignAll(list ?? [for (final n in _nine) _opt(n)])
    ..recents.assignAll(recents);
  set?.call(repo);
  final c = _Controller(repo);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale), padding: padding),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => FormsPickerSheet.show(context, c),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (isSettled) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return c;
}

Finder _card(String name) => find.widgetWithText(FormListCard, name);

Finder _footerCount(String text) => find.byWidgetPredicate(
  (w) => w is RichText && w.text.toPlainText() == text,
);

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

void main() {
  for (final s in _screens) {
    testWidgets('header, search, recents, rows and footer at ${s.width}', (
      tester,
    ) async {
      await _open(
        tester,
        recents: [_recent('punch_in'), _recent('leave_request')],
        width: s.width,
        scale: s.scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Forms'), findsOneWidget);
      expect(find.text('Choose a form to fill in'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.text('Search forms'), findsOneWidget);
      // It grows with large text.
      final search = tester.getSize(find.byType(AppSearchField)).height;
      expect(search, greaterThan(51.5));
      if (s.scale == 1) expect(search, closeTo(52, 0.5));
      expect(find.text('RECENT'), findsOneWidget);
      expect(find.byType(FormRecentChip), findsNWidgets(2));
      expect(find.text('FORMS'), findsOneWidget);
      expect(_card('Punch In'), findsOneWidget);
      expect(
        tester.getSize(_card('Punch In')).height,
        greaterThanOrEqualTo(AppSpacing.formsRow),
      );
      expect(
        find.descendant(
          of: _card('Punch In'),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsOneWidget,
      );
      expect(_footerCount('9 forms'), findsOneWidget);
      expect(find.text('My Submissions'), findsOneWidget);
      // The whole list scrolls; the footer stays.
      final footer = tester.getTopLeft(find.text('My Submissions'));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('My Submissions')), footer);
      expect(_card('Visitor Pass'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long names fit at ${s.width}', (tester) async {
      const long = 'A very long form name that keeps going and going and on';
      await _open(
        tester,
        list: [
          _opt(long),
          _opt('Old screen', type: 'axpert_iview'),
        ],
        recents: [_recent(long.toLowerCase().replaceAll(' ', '_'))],
        width: s.width,
        scale: s.scale,
      );
      expect(tester.takeException(), isNull);
      await _search(tester, 'nothing at all');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search filters by caption; the count follows; clear restores', (
    tester,
  ) async {
    await _open(tester, recents: [_recent('ticket')]);
    await _search(tester, 'PUNCH');
    expect(find.byType(FormListCard), findsNWidgets(2));
    expect(find.text('RECENT'), findsNothing);
    expect(find.byType(FormRecentChip), findsNothing);
    expect(_footerCount('2 forms'), findsOneWidget);
    await _search(tester, 'ticket');
    expect(_footerCount('1 form'), findsOneWidget);
    await _search(tester, 'zzz');
    expect(find.text('No forms found'), findsOneWidget);
    expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
    expect(find.byType(FormListCard), findsNothing);
    expect(_footerCount('0 forms'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('RECENT'), findsOneWidget);
    expect(_footerCount('9 forms'), findsOneWidget);
  });

  testWidgets('no recents, or only unknown ones: no Recent section', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('RECENT'), findsNothing);
    await _open(tester, recents: [_recent('gone')]);
    expect(find.text('RECENT'), findsNothing);
  });

  testWidgets('a card and a recent open the form and close the sheet', (
    tester,
  ) async {
    var c = await _open(tester);
    await tester.tap(_card('Ticket'));
    await tester.pumpAndSettle();
    expect(c.opened, ['Ticket']);
    expect(find.byType(FormsPickerSheet), findsNothing);
    c = await _open(tester, recents: [_recent('punch_out')]);
    await tester.tap(find.byType(FormRecentChip));
    await tester.pumpAndSettle();
    expect(c.opened, ['Punch Out']);
  });

  testWidgets('My Submissions closes the sheet and goes there', (tester) async {
    final c = await _open(tester);
    await tester.tap(find.text('My Submissions'));
    await tester.pumpAndSettle();
    expect(c.submissions, 1);
    expect(find.byType(FormsPickerSheet), findsNothing);
  });

  testWidgets('the close button closes the sheet', (tester) async {
    await _open(tester);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(FormsPickerSheet), findsNothing);
  });

  testWidgets('cards and buttons read as buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, recents: [_recent('ticket')]);
    for (final label in [
      'Punch In',
      'Open Ticket',
      'My Submissions',
      'Close',
    ]) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(node.flagsCollection.isButton, isTrue, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('a form looks the same as a chip and as a card', (tester) async {
    await _open(tester, recents: [_recent('punch_in')]);
    final chip = tester.widget<FormRecentChip>(find.byType(FormRecentChip));
    final card = tester.widget<FormListCard>(_card('Punch In'));
    final expected = FormIcons.of(id: 'punch_in', caption: 'Punch In');
    for (final p in [chip.picture, card.picture]) {
      expect(p.icon, expected.icon);
      expect(p.tone, AppTones.green);
    }
  });

  testWidgets('unavailable options are listed, inert and not counted', (
    tester,
  ) async {
    await _open(
      tester,
      list: [
        _opt('Leave'),
        _opt('Old screen', type: 'axpert_iview'),
      ],
    );
    expect(find.text('NOT AVAILABLE ON MOBILE YET'), findsOneWidget);
    expect(tester.widget<FormListCard>(_card('Old screen')).onTap, isNull);
    expect(
      find.descendant(
        of: _card('Old screen'),
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsNothing,
    );
    expect(_footerCount('1 form'), findsOneWidget);
  });

  testWidgets('loading shows skeleton cards, no spinner, no footer', (
    tester,
  ) async {
    await _open(
      tester,
      list: const [],
      set: (r) => r.isLoaded.value = false,
      isSettled: false,
    );
    expect(find.byType(AppSkeleton), findsNWidgets(5));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(AppSpinner), findsNothing);
    expect(find.text('My Submissions'), findsNothing);
  });

  testWidgets('empty and error states', (tester) async {
    await _open(tester, list: const []);
    expect(find.text('No forms available yet'), findsOneWidget);
    late _Options repo;
    await _open(
      tester,
      list: const [],
      width: 320,
      scale: 1.3,
      set: (r) {
        repo = r;
        r.isLoaded.value = false;
        r.hasError.value = true;
      },
    );
    expect(find.text("We couldn't load your forms."), findsOneWidget);
    expect(find.byType(TextButton), findsOneWidget, reason: 'only "open"');
    final before = repo.refreshed;
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    expect(repo.refreshed, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the footer keeps clear of the system bar', (tester) async {
    await _open(tester, padding: const EdgeInsets.only(bottom: 48));
    final sheet = tester.getBottomLeft(find.byType(BottomSheet)).dy;
    final button = tester.getBottomLeft(find.text('My Submissions')).dy;
    expect(sheet - button, greaterThanOrEqualTo(48));
  });

  testWidgets('a long list builds only what is near the screen', (
    tester,
  ) async {
    await _open(tester, list: [for (var i = 0; i < 500; i++) _opt('Form $i')]);
    expect(
      find.byType(FormListCard, skipOffstage: false).evaluate().length,
      lessThan(30),
    );
    expect(_footerCount('500 forms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
