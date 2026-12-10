import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app_config.dart';
import '../models/notice.dart';
import '../services/calendar_service.dart';
import '../services/ics_builder.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import 'groups_screen.dart';

/// 「我的」页：账号、群绑定入口、服务器地址、ICS 导出、退出登录。
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _exporting = false;

  Future<void> _editBaseUrl() async {
    final state = AppScope.read(context);
    final controller = TextEditingController(text: state.baseUrl);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('服务器地址'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: AppConfig.defaultApiBaseUrl,
            helperText: '模拟器用 10.0.2.2，真机用电脑局域网 IP',
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty || !mounted) return;
    await state.updateBaseUrl(value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('服务器地址已更新：${state.baseUrl}')));
  }

  Future<void> _exportIcs() async {
    final state = AppScope.read(context);
    final notices = state.notices.where((notice) => notice.startAt != null).toList(growable: false);
    if (notices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无可导出的通知（需要结构化时间）')));
      return;
    }
    setState(() => _exporting = true);
    try {
      final content = IcsBuilder.buildCalendar(notices);
      final path = await CalendarService.writeCalendarFile(content, IcsBuilder.suggestFileName(DateTime.now()));
      if (!mounted) return;
      setState(() => _exporting = false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ICS 日历已生成'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('已导出 ${notices.length} 条通知到：', style: captionStyleOf(context)),
              const SizedBox(height: 6),
              SelectableText(path, style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 12),
              Text(
                '• 用系统日历打开该文件即可导入；\n'
                '• 把文件放到可访问的服务器上，用日历「订阅」该 URL，可随通知自动更新。',
                style: captionStyleOf(context).copyWith(height: 1.6),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: content));
                messenger.showSnackBar(const SnackBar(content: Text('ICS 内容已复制')));
              },
              child: const Text('复制内容'),
            ),
            FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('知道了')),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$error')));
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('退出后需要重新输入手机号与密码。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('退出')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await AppScope.read(context).logout();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final user = state.user;
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                const CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white24,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        user == null ? '未登录' : user.maskedPhone,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user == null ? '请重新登录' : '已登录 · 关注 ${state.myGroups.length} 个群',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const _GroupHeader(),
          const SizedBox(height: 8),
          NoticeStatsBar(notices: state.notices),
          ListTile(
            leading: const Icon(Icons.group_outlined),
            title: const Text('群绑定'),
            subtitle: Text(
              state.myGroups.isEmpty ? '尚未绑定群，点击进入接入向导' : '已绑定 ${state.myGroups.length} 个群',
              style: captionStyleOf(context),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const GroupsScreen()),
            ),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('服务器地址'),
            subtitle: Text(state.baseUrl, style: captionStyleOf(context)),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: _editBaseUrl,
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.ios_share_outlined),
            title: const Text('导出 ICS 日历'),
            subtitle: Text('把 ${state.notices.length} 条通知导出为 .ics 文件', style: captionStyleOf(context)),
            trailing: _exporting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.chevron_right),
            onTap: _exporting ? null : _exportIcs,
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('关于'),
            subtitle: Text('${AppConfig.appName} · ${AppConfig.appSlogan}', style: captionStyleOf(context)),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: AppConfig.appName,
              applicationVersion: '1.0.0',
              applicationLegalese: AppConfig.appSlogan,
              children: const <Widget>[
                SizedBox(height: 12),
                Text(
                  '客户端按项目文档实现：首页三视图（临期 / 时间线 / 全部）、'
                  '登录与群绑定、主动上传与粘贴识别、待确认区人工闭环、'
                  '单条加日历与 ICS 导出。\n\n'
                  '技术栈：Flutter + REST API（Node.js 后端）。',
                  style: TextStyle(fontSize: 13, height: 1.6),
                ),
              ],
            ),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.logout, color: Color(0xFFC62828)),
            title: const Text('退出登录', style: TextStyle(color: Color(0xFFC62828))),
            onTap: _logout,
          ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text('账号与数据', style: captionStyleOf(context)),
    );
  }
}

/// 通知状态统计入口（便于演示与自测时快速确认数据量）。
class NoticeStatsBar extends StatelessWidget {
  const NoticeStatsBar({super.key, required this.notices});

  final List<Notice> notices;

  @override
  Widget build(BuildContext context) {
    final published = notices.where((notice) => notice.isPublished).length;
    final pending = notices.where((notice) => notice.isPending).length;
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDEFF5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: <Widget>[
          _StatItem(label: '已发布', value: published, color: theme.colorScheme.primary),
          _StatItem(label: '待确认', value: pending, color: const Color(0xFFB26A00)),
          _StatItem(label: '总计', value: notices.length, color: const Color(0xFF4B5563)),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          '$value',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(label, style: captionStyleOf(context)),
      ],
    );
  }
}
