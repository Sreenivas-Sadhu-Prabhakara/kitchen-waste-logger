import 'package:flutter/widgets.dart';

import '../data/log_store.dart';

/// Hands the log down the tree and rebuilds the screens when it changes.
class LogScope extends InheritedNotifier<LogStore> {
  const LogScope({
    required LogStore super.notifier,
    required super.child,
    super.key,
  });

  static LogStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LogScope>()!.notifier!;

  /// For callbacks that act but need not rebuild.
  static LogStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LogScope>()!.notifier!;
}
