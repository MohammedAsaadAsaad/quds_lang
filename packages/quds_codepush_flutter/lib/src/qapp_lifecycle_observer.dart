import 'package:flutter/widgets.dart';

/// Lightweight Flutter `WidgetsBindingObserver` wrapper bridging OS
/// foreground/background lifecycle events (`resumed`, `inactive`, `paused`,
/// `hidden`, `detached`) into `.qapp` / Quds UI hosts cleanly.
class QappLifecycleObserver extends StatefulWidget {
  const QappLifecycleObserver({
    super.key,
    required this.onLifecycleChanged,
    required this.child,
  });

  final void Function(String stateName) onLifecycleChanged;
  final Widget child;

  @override
  State<QappLifecycleObserver> createState() => _QappLifecycleObserverState();
}

class _QappLifecycleObserverState extends State<QappLifecycleObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.onLifecycleChanged(state.name);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
