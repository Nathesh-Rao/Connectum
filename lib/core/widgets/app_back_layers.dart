import 'package:flutter/widgets.dart';

/// What takes Back inside a screen that decides it in one place (the home
/// shell): each layer says whether it used the press. The newest is asked
/// first, so the innermost thing closes first.
class AppBackLayers {
  final _layers = <bool Function()>[];

  /// Returns how to take the layer out again.
  VoidCallback add(bool Function() takeBack) {
    _layers.add(takeBack);
    return () => _layers.remove(takeBack);
  }

  bool take() {
    for (final layer in _layers.reversed.toList()) {
      if (layer()) return true;
    }
    return false;
  }
}

class AppBackScope extends InheritedWidget {
  const AppBackScope({super.key, required this.layers, required super.child});

  final AppBackLayers layers;

  /// Null outside a screen that collects Back: the widget then handles it
  /// itself with a `PopScope`.
  static AppBackLayers? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppBackScope>()?.layers;

  @override
  bool updateShouldNotify(AppBackScope old) => layers != old.layers;
}

/// Back for [child]: through the collecting screen's layers when there is one
/// above, else a `PopScope` of its own that is used while [isBlocking].
/// [takeBack] closes what is open and answers true, or answers false when
/// there is nothing to close (or this part of the screen is hidden).
class AppBackLayer extends StatefulWidget {
  const AppBackLayer({
    super.key,
    required this.takeBack,
    required this.child,
    this.isBlocking = false,
  });

  final bool Function() takeBack;
  final bool isBlocking;
  final Widget child;

  @override
  State<AppBackLayer> createState() => _AppBackLayerState();
}

class _AppBackLayerState extends State<AppBackLayer> {
  AppBackLayers? _layers;
  VoidCallback? _remove;

  bool _take() => mounted && widget.takeBack();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layers = AppBackScope.maybeOf(context);
    if (layers == _layers) return;
    _remove?.call();
    _layers = layers;
    _remove = layers?.add(_take);
  }

  @override
  void dispose() {
    _remove?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_layers != null) return widget.child;
    return PopScope(
      canPop: !widget.isBlocking,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.takeBack();
      },
      child: widget.child,
    );
  }
}
