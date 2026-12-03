import 'dart:async';

import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/features/forms/forms.dart';
import '../data/studio_form.dart';
import '../studio_scope_binding.dart';

/// The real form screen on the sample with every field type.
class AllFieldsFormScene extends StatefulWidget {
  const AllFieldsFormScene({super.key});

  @override
  State<AllFieldsFormScene> createState() => _AllFieldsFormSceneState();
}

class _AllFieldsFormSceneState extends State<AllFieldsFormScene> {
  late final _launch = StudioForm.launch();

  @override
  Widget build(BuildContext context) => StudioScope<FormController>(
    tag: _launch.tag,
    create: () => StudioForm.controller(_launch),
    afterPut: (c) => unawaited(_fillWhenOpen(c)),
    builder: (context, c) => ColoredBox(
      color: AppColors.fill,
      child: SafeArea(bottom: false, child: FormView(launch: _launch)),
    ),
  );

  Future<void> _fillWhenOpen(FormController c) async {
    for (var i = 0; i < 100 && mounted; i++) {
      if (c.definition != null && c.fields.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (mounted && c.fields.isNotEmpty) StudioForm.fill(c);
  }
}
