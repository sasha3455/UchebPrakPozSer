import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/auth_notifier.dart';

class InactivityWatcher extends StatefulWidget {
  const InactivityWatcher({required this.auth, required this.child, super.key});
  final AuthNotifier auth;
  final Widget child;
  @override
  State<InactivityWatcher> createState() => _InactivityWatcherState();
}

class _InactivityWatcherState extends State<InactivityWatcher> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  bool _key(KeyEvent event) {
    widget.auth.activity();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => widget.auth.activity(),
    onPointerMove: (_) => widget.auth.activity(),
    onPointerSignal: (_) => widget.auth.activity(),
    child: Consumer<AuthNotifier>(
      builder: (context, auth, _) => Stack(
        children: [
          widget.child,
          if (auth.warning)
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Выход через 30 секунд без действий'),
                      TextButton(
                        onPressed: auth.activity,
                        child: const Text('Продолжить'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
