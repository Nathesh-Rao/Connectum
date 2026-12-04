import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/home_shell/home_back.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A home with two tabs (0 is the chat list) and a search mode on it.
class _Shell extends StatefulWidget {
  const _Shell({super.key, required this.now});

  final DateTime Function() now;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int tab = 0;
  bool isSearching = false;
  bool isDialOpen = false;

  void set(VoidCallback change) => setState(change);

  late final HomeBack flow = HomeBack(
    isOnChats: () => tab == 0,
    goToChats: () => setState(() => tab = 0),
    showToast: () => AppPillToast.show(
      context,
      AppTexts.pressBackAgain,
      bottomClearance: 60,
    ),
    hideToast: AppPillToast.hide,
    now: widget.now,
  );

  @override
  Widget build(BuildContext context) => HomeBackGuard(
    flow: flow,
    child: Scaffold(
      body: AppBackLayer(
        takeBack: () {
          if (tab != 0 || !isSearching) return false;
          setState(() => isSearching = false);
          return true;
        },
        child: AppBackLayer(
          takeBack: () {
            if (!isDialOpen) return false;
            setState(() => isDialOpen = false);
            return true;
          },
          child: Text('tab $tab search $isSearching dial $isDialOpen'),
        ),
      ),
    ),
  );
}

bool _guardCanPop(WidgetTester t) =>
    (t.widgetList(find.byWidgetPredicate((w) => w is PopScope)).first
            as PopScope)
        .canPop;

void main() {
  late List<String> platformCalls;
  late DateTime now;
  late GlobalKey<_ShellState> shell;

  Future<void> boot(WidgetTester t) async {
    platformCalls = [];
    now = DateTime(2026, 12, 4, 12);
    shell = GlobalKey<_ShellState>();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    addTearDown(AppPillToast.hide);
    await t.pumpWidget(
      MaterialApp(
        home: _Shell(key: shell, now: () => now),
      ),
    );
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
  }

  int exits() => platformCalls.where((m) => m == 'SystemNavigator.pop').length;

  final toast = find.text(AppTexts.pressBackAgain);

  Future<void> settle(WidgetTester t) async {
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('another tab goes to the chat list first', (t) async {
    await boot(t);
    shell.currentState!.set(() => shell.currentState!.tab = 1);
    await t.pump();
    await back(t);
    expect(shell.currentState!.tab, 0);
    expect(toast, findsNothing);
    expect(exits(), 0);
  });

  testWidgets('chat list: toast, then a second back within 2 s exits', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await boot(t);
    await back(t);
    expect(toast, findsOneWidget);
    expect(exits(), 0);
    expect(
      t.getSemantics(find.bySemanticsLabel(AppTexts.pressBackAgain)),
      matchesSemantics(label: AppTexts.pressBackAgain, isLiveRegion: true),
    );
    now = now.add(const Duration(milliseconds: 1500));
    await back(t);
    expect(exits(), 1);
    expect(toast, findsNothing);
    await settle(t);
    handle.dispose();
  });

  testWidgets('after 2 s the toast shows again instead', (t) async {
    await boot(t);
    await back(t);
    now = now.add(const Duration(seconds: 3));
    await settle(t);
    expect(toast, findsNothing);
    await back(t);
    expect(toast, findsOneWidget);
    expect(exits(), 0);
    await settle(t);
  });

  testWidgets('the toast never stacks and takes no touch', (t) async {
    await boot(t);
    final context = shell.currentContext!;
    AppPillToast.show(context, AppTexts.pressBackAgain);
    AppPillToast.show(context, AppTexts.pressBackAgain);
    await t.pump();
    expect(toast, findsOneWidget);
    expect(
      find.ancestor(of: toast, matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    await settle(t);
    expect(toast, findsNothing);
  });

  testWidgets('a sheet takes back first', (t) async {
    await boot(t);
    showModalBottomSheet<void>(
      context: shell.currentContext!,
      builder: (_) => const Text('sheet'),
    );
    await t.pumpAndSettle();
    await back(t);
    await t.pumpAndSettle();
    expect(find.text('sheet'), findsNothing);
    expect(toast, findsNothing);
    expect(exits(), 0);
  });

  testWidgets('a dialog takes back first', (t) async {
    await boot(t);
    showDialog<void>(
      context: shell.currentContext!,
      builder: (_) => const Dialog(child: Text('dialog')),
    );
    await t.pumpAndSettle();
    await back(t);
    await t.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(toast, findsNothing);
  });

  testWidgets('search mode takes back first; inner layers before outer', (
    t,
  ) async {
    await boot(t);
    shell.currentState!.set(() {
      shell.currentState!.isSearching = true;
      shell.currentState!.isDialOpen = true;
    });
    await t.pump();
    await back(t);
    expect(shell.currentState!.isDialOpen, isFalse);
    expect(shell.currentState!.isSearching, isTrue);
    await back(t);
    expect(shell.currentState!.isSearching, isFalse);
    expect(toast, findsNothing);
    expect(exits(), 0);
  });

  testWidgets('the keyboard closes first', (t) async {
    await boot(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(t.view.reset);
    await back(t);
    expect(toast, findsNothing);
    expect(exits(), 0);
  });

  testWidgets('a pushed screen pops as usual', (t) async {
    await boot(t);
    Navigator.of(shell.currentContext!).push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('p'))),
    );
    await t.pumpAndSettle();
    await back(t);
    await t.pumpAndSettle();
    expect(find.text('p'), findsNothing);
    expect(toast, findsNothing);
    expect(exits(), 0);
  });

  testWidgets(
    'iOS shows no toast and holds nothing',
    (t) async {
      await boot(t);
      expect(_guardCanPop(t), isTrue);
      expect(toast, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('Android holds back on the home', (t) async {
    await boot(t);
    expect(defaultTargetPlatform, TargetPlatform.android);
    expect(_guardCanPop(t), isFalse);
  });
}
