import 'package:material_ui/material_ui.dart';

import '../state/app_scope.dart';
import '../state/app_state.dart';
import 'notice_home_screen.dart';
import 'pending_screen.dart';
import 'profile_screen.dart';
import 'upload_screen.dart';

/// 登录后的主框架：底部四个入口（通知 / 待确认 / 上传 / 我的）。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const List<Widget> _pages = <Widget>[
    NoticeHomeScreen(),
    PendingScreen(),
    UploadScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pendingCount = state.pending.length;
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.notifications_none_outlined),
            selectedIcon: Icon(Icons.notifications_active_outlined),
            label: '通知',
          ),
          NavigationDestination(
            icon: _PendingIcon(count: pendingCount),
            selectedIcon: _PendingIcon(count: pendingCount, selected: true),
            label: '待确认',
          ),
          const NavigationDestination(
            icon: Icon(Icons.cloud_upload_outlined),
            selectedIcon: Icon(Icons.cloud_upload),
            label: '上传',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}

class _PendingIcon extends StatelessWidget {
  const _PendingIcon({required this.count, this.selected = false});

  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(selected ? Icons.inbox : Icons.inbox_outlined);
    if (count <= 0) return icon;
    return Badge.count(count: count, child: icon);
  }
}

/// 供页面统一处理异步回调中的错误提示。
void showStateError(BuildContext context, AppState state) {
  final message = state.error;
  if (message == null || message.isEmpty) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  state.clearError();
}
