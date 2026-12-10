import 'package:flutter/widgets.dart';

import 'app_state.dart';

/// 把 [AppState] 注入组件树，并在状态变化时自动重建依赖它的组件。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// 订阅状态变化（在 build 中调用）。
  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 未找到，请检查组件树是否包裹了 AppScope');
    return scope!.notifier!;
  }

  /// 只读取状态、不订阅（在回调中使用）。
  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 未找到，请检查组件树是否包裹了 AppScope');
    return scope!.notifier!;
  }
}
