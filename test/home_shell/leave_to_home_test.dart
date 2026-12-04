import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/core/routes/leave_to_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Chat extends StatelessWidget {
  const _Chat();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GestureDetector(
      onTap: () => LeaveToHome.leave(context),
      child: const Text('chat'),
    ),
  );
}

void main() {
  tearDown(Get.reset);

  Future<void> boot(WidgetTester t, String initial) async {
    await t.pumpWidget(
      GetMaterialApp(
        initialRoute: initial,
        getPages: [
          GetPage(name: '/only', page: _Chat.new),
          GetPage(
            name: AppRoutes.chats,
            page: () => const Scaffold(body: Text('chat list')),
          ),
        ],
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('a chat with nothing under it leaves to the chat list', (
    t,
  ) async {
    await boot(t, '/only');
    await t.tap(find.text('chat'));
    await t.pumpAndSettle();
    expect(find.text('chat list'), findsOneWidget);
  });

  testWidgets('a pushed chat just pops', (t) async {
    await boot(t, AppRoutes.chats);
    Get.toNamed<void>('/only');
    await t.pumpAndSettle();
    await t.tap(find.text('chat'));
    await t.pumpAndSettle();
    expect(find.text('chat list'), findsOneWidget);
    expect(find.text('chat'), findsNothing);
  });
}
