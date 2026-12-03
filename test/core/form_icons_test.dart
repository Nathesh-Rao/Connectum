import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/form_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _table = <(String, IconData, AppTone)>[
  ('Punch In', Icons.login_rounded, AppTones.green),
  ('Punch Out', Icons.logout_rounded, AppTones.red),
  ('Leave Request', Icons.calendar_month_rounded, AppTones.violet),
  ('Apply for leave', Icons.calendar_month_rounded, AppTones.violet),
  ('Leave balance', Icons.account_balance_wallet_rounded, AppTones.violet),
  ('Regularize Attendance', Icons.event_available_rounded, AppTones.indigo),
  ('Regularise day', Icons.event_available_rounded, AppTones.indigo),
  ('Work from Home', Icons.home_rounded, AppTones.sky),
  ('WFH request', Icons.home_rounded, AppTones.sky),
  ('Ticket', Icons.support_agent_rounded, AppTones.blue),
  ('Support issue', Icons.support_agent_rounded, AppTones.blue),
  ('Complaint', Icons.report_problem_rounded, AppTones.red),
  ('Expenses', Icons.receipt_long_rounded, AppTones.teal),
  ('Travel claim', Icons.receipt_long_rounded, AppTones.teal),
  ('Travel Request', Icons.flight_takeoff_rounded, AppTones.sky),
  ('Visitor pass', Icons.badge_rounded, AppTones.purple),
  ('Site visit', Icons.flight_takeoff_rounded, AppTones.sky),
  ('Asset request', Icons.inventory_2_rounded, AppTones.purple),
  ('Purchase orders', Icons.shopping_cart_rounded, AppTones.indigo),
  ('Vendor', Icons.storefront_rounded, AppTones.indigo),
  ('Payment', Icons.payments_rounded, AppTones.green),
  ('Loan', Icons.savings_rounded, AppTones.green),
  ('Feedback', Icons.rate_review_rounded, AppTones.purple),
  ('Onboarding', Icons.person_add_alt_1_rounded, AppTones.blue),
  ('Resignation', Icons.exit_to_app_rounded, AppTones.red),
  ('Timesheet', Icons.schedule_rounded, AppTones.teal),
  ('Overtime', Icons.more_time_rounded, AppTones.amber),
  ('Permission', Icons.pending_actions_rounded, AppTones.violet),
  ('Transfer', Icons.swap_horiz_rounded, AppTones.indigo),
  ('Task', Icons.task_alt_rounded, AppTones.teal),
  ('Delivery', Icons.local_shipping_rounded, AppTones.teal),
  ('Audit checklist', Icons.fact_check_rounded, AppTones.teal),
  ('Safety incident', Icons.health_and_safety_rounded, AppTones.red),
  ('Repair', Icons.build_rounded, AppTones.slate),
  ('Training', Icons.school_rounded, AppTones.violet),
  ('Meeting booking', Icons.event_rounded, AppTones.sky),
  ('Sales lead', Icons.groups_rounded, AppTones.blue),
  ('Project', Icons.account_tree_rounded, AppTones.indigo),
  ('Contract', Icons.article_rounded, AppTones.slate),
  ('Report', Icons.assessment_rounded, AppTones.blue),
  ('Approval request', Icons.approval_rounded, AppTones.indigo),
];

void main() {
  test('caption in, icon and tone out', () {
    for (final (caption, icon, tone) in _table) {
      final picture = FormIcons.of(id: 'f', caption: caption);
      expect(picture.icon, icon, reason: caption);
      expect(picture.tone, tone, reason: caption);
    }
  });

  test('case does not matter; short words match whole only', () {
    expect(
      FormIcons.match('LEAVE REQUEST')!.icon,
      Icons.calendar_month_rounded,
    );
    expect(FormIcons.match('Pole'), isNull);
    expect(FormIcons.match('Bottle'), isNull);
  });

  test("the form's name speaks when the caption says nothing", () {
    for (final name in ['leave_request', 'leaveRequest']) {
      expect(
        FormIcons.of(id: name, caption: 'Zzz').icon,
        Icons.calendar_month_rounded,
        reason: name,
      );
    }
  });

  test('a server icon key wins; the generic data-entry one is ignored', () {
    final link = FormIcons.of(id: 'a', caption: 'Leave', serverIcon: 'bolt');
    expect(link.icon, Icons.bolt_rounded);
    expect(link.tone, AppTones.violet);
    expect(
      FormIcons.of(id: 'a', caption: 'Leave', serverIcon: 'edit_note').icon,
      Icons.calendar_month_rounded,
    );
  });

  test('unknown: the page icon in a tone fixed by the id', () {
    final a = FormIcons.of(id: 'zzz', caption: 'Zzz');
    expect(a.icon, FormIcons.fallbackIcon);
    expect(FormIcons.fallbackTones, contains(a.tone));
    expect(FormIcons.of(id: 'zzz', caption: 'Another name').tone, a.tone);
    expect(FormIcons.of(id: 'ZZZ').tone, a.tone);
    // Pinned, so a change to the hash or the palette is seen.
    expect(FormIcons.toneOf('a'), AppTones.violet);
    expect(FormIcons.toneOf('b'), AppTones.teal);
    expect(
      {for (var i = 0; i < 60; i++) FormIcons.toneOf('form$i')}.length,
      FormIcons.fallbackTones.length,
    );
  });
}
