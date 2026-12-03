import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/utils/utils.dart';
import 'data/studio_clock.dart';

/// Puts a scene's real controller where the real screen looks for it
/// (`Get.find`), freezes the clock the screens read, and takes both away
/// when the scene closes. The one place of the studio that registers a
/// controller; debug only.
class StudioScope<T extends GetxController> extends StatefulWidget {
  const StudioScope({
    super.key,
    required this.create,
    required this.builder,
    this.afterPut,
  });

  final T Function() create;
  final Widget Function(BuildContext context, T controller) builder;

  /// Called once the controller is registered and its `onInit` has run.
  final void Function(T controller)? afterPut;

  @override
  State<StudioScope<T>> createState() => _StudioScopeState<T>();
}

class _StudioScopeState<T extends GetxController>
    extends State<StudioScope<T>> {
  DateTime Function() _before = DateTime.now;
  late final T _controller;

  @override
  void initState() {
    super.initState();
    _before = RelativeTime.clock;
    RelativeTime.clock = () => StudioClock.now;
    if (Get.isRegistered<T>()) Get.delete<T>(force: true);
    _controller = Get.put<T>(widget.create());
    widget.afterPut?.call(_controller);
  }

  @override
  void dispose() {
    RelativeTime.clock = _before;
    if (Get.isRegistered<T>() && identical(Get.find<T>(), _controller)) {
      Get.delete<T>(force: true);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
