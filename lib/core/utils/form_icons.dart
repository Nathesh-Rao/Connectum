import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';

/// The icon and colour of a form.
class FormPicture {
  const FormPicture(this.icon, this.tone);

  final IconData icon;
  final AppTone tone;
}

class FormIconRule {
  const FormIconRule(this.keywords, this.icon, this.tone);

  /// Lower-case words or phrases. The last word of a keyword also matches a
  /// longer word that starts with it, from 4 letters ("leave" finds "leaves").
  final List<String> keywords;
  final IconData icon;
  final AppTone tone;
}

/// The one place that picks a form's icon and colour, so a form looks the
/// same wherever it is drawn. The server names no icon or colour for a form,
/// so they are worked out here, in this order: an icon key the server did
/// name (a category's), the words of the caption, the words of the form's
/// name, then the plain page icon in a colour hashed from the form's id.
/// First rule wins, so the list runs from specific to general.
class FormIcons {
  FormIcons._();

  static const fallbackIcon = Icons.description_rounded;

  static const fallbackTones = <AppTone>[
    AppTones.blue,
    AppTones.violet,
    AppTones.teal,
    AppTones.indigo,
    AppTones.purple,
    AppTones.sky,
  ];

  /// The category icons the server names. `edit_note`, which every data-entry
  /// form shares, says nothing about one form and is left out.
  static const serverIcons = <String, IconData>{
    'download': Icons.download_rounded,
    'upload': Icons.upload_rounded,
    'query_stats': Icons.query_stats_rounded,
    'link': Icons.link_rounded,
    'bolt': Icons.bolt_rounded,
    'history': Icons.history_rounded,
  };

  static const rules = <FormIconRule>[
    FormIconRule(
      ['leave balance'],
      Icons.account_balance_wallet_rounded,
      AppTones.violet,
    ),
    FormIconRule(['work from home', 'wfh'], Icons.home_rounded, AppTones.sky),
    FormIconRule(
      ['punch in', 'check in', 'clock in'],
      Icons.login_rounded,
      AppTones.green,
    ),
    FormIconRule(
      ['punch out', 'check out', 'clock out'],
      Icons.logout_rounded,
      AppTones.red,
    ),
    FormIconRule(
      [
        'regularize',
        'regularise',
        'regularization',
        'regularisation',
        'attendance',
      ],
      Icons.event_available_rounded,
      AppTones.indigo,
    ),
    FormIconRule(
      ['leave', 'vacation', 'time off', 'holiday'],
      Icons.calendar_month_rounded,
      AppTones.violet,
    ),
    FormIconRule(
      ['permission'],
      Icons.pending_actions_rounded,
      AppTones.violet,
    ),
    FormIconRule(['overtime', 'ot'], Icons.more_time_rounded, AppTones.amber),
    FormIconRule(
      ['time sheet', 'timesheet', 'hours'],
      Icons.schedule_rounded,
      AppTones.teal,
    ),
    FormIconRule(
      ['task', 'todo', 'to do'],
      Icons.task_alt_rounded,
      AppTones.teal,
    ),
    FormIconRule(
      ['ticket', 'support', 'issue', 'helpdesk'],
      Icons.support_agent_rounded,
      AppTones.blue,
    ),
    FormIconRule(
      ['complaint', 'grievance'],
      Icons.report_problem_rounded,
      AppTones.red,
    ),
    FormIconRule(
      ['expense', 'claim', 'reimbursement'],
      Icons.receipt_long_rounded,
      AppTones.teal,
    ),
    FormIconRule(['loan', 'advance'], Icons.savings_rounded, AppTones.green),
    FormIconRule(
      ['invoice', 'bill', 'payment', 'payroll', 'salary'],
      Icons.payments_rounded,
      AppTones.green,
    ),
    FormIconRule(['visitor'], Icons.badge_rounded, AppTones.purple),
    FormIconRule(
      ['travel', 'trip', 'visit'],
      Icons.flight_takeoff_rounded,
      AppTones.sky,
    ),
    FormIconRule(
      ['vendor', 'supplier'],
      Icons.storefront_rounded,
      AppTones.indigo,
    ),
    FormIconRule(
      ['purchase', 'po', 'order', 'requisition'],
      Icons.shopping_cart_rounded,
      AppTones.indigo,
    ),
    FormIconRule(
      ['delivery', 'shipment', 'dispatch'],
      Icons.local_shipping_rounded,
      AppTones.teal,
    ),
    FormIconRule(
      ['inventory', 'stock', 'asset'],
      Icons.inventory_2_rounded,
      AppTones.purple,
    ),
    FormIconRule(
      ['quality', 'inspection', 'audit', 'checklist'],
      Icons.fact_check_rounded,
      AppTones.teal,
    ),
    FormIconRule(
      ['safety', 'incident', 'accident'],
      Icons.health_and_safety_rounded,
      AppTones.red,
    ),
    FormIconRule(
      ['maintenance', 'repair', 'service request'],
      Icons.build_rounded,
      AppTones.slate,
    ),
    FormIconRule(
      ['feedback', 'survey', 'review', 'rating'],
      Icons.rate_review_rounded,
      AppTones.purple,
    ),
    FormIconRule(
      ['resignation', 'exit'],
      Icons.exit_to_app_rounded,
      AppTones.red,
    ),
    FormIconRule(
      ['onboarding', 'joining', 'hiring', 'recruitment', 'interview'],
      Icons.person_add_alt_1_rounded,
      AppTones.blue,
    ),
    FormIconRule(
      ['training', 'learning'],
      Icons.school_rounded,
      AppTones.violet,
    ),
    FormIconRule(
      ['meeting', 'appointment', 'booking'],
      Icons.event_rounded,
      AppTones.sky,
    ),
    FormIconRule(['transfer'], Icons.swap_horiz_rounded, AppTones.indigo),
    FormIconRule(
      ['customer', 'lead', 'sales'],
      Icons.groups_rounded,
      AppTones.blue,
    ),
    FormIconRule(['project'], Icons.account_tree_rounded, AppTones.indigo),
    FormIconRule(
      ['document', 'contract', 'agreement'],
      Icons.article_rounded,
      AppTones.slate,
    ),
    FormIconRule(['report'], Icons.assessment_rounded, AppTones.blue),
    FormIconRule(
      ['approval', 'request'],
      Icons.approval_rounded,
      AppTones.indigo,
    ),
  ];

  /// [id] is the form's name (a link's option id), [serverIcon] an icon key
  /// the server named, [fallback] the icon when nothing else says one.
  static FormPicture of({
    required String id,
    String caption = '',
    String serverIcon = '',
    IconData fallback = fallbackIcon,
  }) {
    final rule = match(caption) ?? match(id);
    final tone = rule?.tone ?? toneOf(id.isEmpty ? caption : id);
    return FormPicture(serverIcons[serverIcon] ?? rule?.icon ?? fallback, tone);
  }

  /// The same [id] gives the same tone on every phone and every run.
  static AppTone toneOf(String id) {
    var h = 0;
    for (final u in id.toLowerCase().codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return fallbackTones[h % fallbackTones.length];
  }

  static FormIconRule? match(String text) {
    final words = _words(text);
    if (words.isEmpty) return null;
    for (final rule in rules) {
      for (final keyword in rule.keywords) {
        if (_has(words, keyword)) return rule;
      }
    }
    return null;
  }

  /// "leaveRequest" and "leave_request" as "leave request".
  static List<String> _words(String text) => [
    for (final w
        in text
            .replaceAllMapped(
              RegExp(r'([a-z0-9])([A-Z])'),
              (m) => '${m[1]} ${m[2]}',
            )
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9]+')))
      if (w.isNotEmpty) w,
  ];

  static bool _has(List<String> words, String keyword) {
    final k = _words(keyword);
    for (var i = 0; i + k.length <= words.length; i++) {
      var isHit = true;
      for (var j = 0; j < k.length && isHit; j++) {
        final w = words[i + j];
        isHit =
            w == k[j] ||
            j == k.length - 1 && k[j].length >= 4 && w.startsWith(k[j]);
      }
      if (isHit) return true;
    }
    return false;
  }
}
