import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/bind_code.dart';
import '../models/notice_group.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import 'home_shell.dart';

/// 群管理页：接入向导 + 机器人已加入的群 + 已绑定的群。
///
/// 绑定流程（`项目计划.md`「选群与群绑定」）：
/// App 生成 6 位绑定码 → 用户在该群发 `@机器人 绑定 123456` →
/// 服务器校验 → 用户刷新后该群的通知可见。
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = AppScope.read(context);
      state.refreshGroups();
    });
  }

  Future<void> _refresh() async {
    final state = AppScope.read(context);
    await state.refreshGroups();
    if (!mounted) return;
    showStateError(context, state);
  }

  Future<void> _requestBindCode() async {
    final state = AppScope.read(context);
    final code = await state.requestBindCode();
    if (!mounted) return;
    if (code == null) {
      showStateError(context, state);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _BindCodeDialog(code: code),
    );
    if (!mounted) return;
    await state.refreshGroups();
  }

  Future<void> _toggleGroup(NoticeGroup group, bool enabled) async {
    final state = AppScope.read(context);
    final ok = await state.setGroupEnabled(group, enabled);
    if (!mounted) return;
    if (!ok) showStateError(context, state);
  }

  Future<void> _renameGroup(NoticeGroup group) async {
    final state = AppScope.read(context);
    final controller = TextEditingController(text: group.name);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('群备注名'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '给这个群起个名字'),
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
    final ok = await state.renameGroup(group, value);
    if (!mounted) return;
    if (!ok) showStateError(context, state);
  }

  Future<void> _unbindGroup(NoticeGroup group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('解绑该群？'),
        content: const Text('解绑后将不再看到该群的通知，机器人仍在该群里。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('解绑')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.read(context);
    final ok = await state.unbindGroup(group);
    if (!mounted) return;
    if (!ok) showStateError(context, state);
  }

  Future<void> _deleteGroup(NoticeGroup group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除该群？'),
        content: const Text('将从机器人群列表移除，并清掉所有人的绑定关系。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final state = AppScope.read(context);
    final ok = await state.deleteGroup(group);
    if (!mounted) return;
    if (!ok) showStateError(context, state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final boundIds = state.myGroups.map((group) => group.groupId).toSet();
    return Scaffold(
      appBar: AppBar(
        title: const Text('群绑定'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: state.loadingGroups ? null : _refresh,
            icon: state.loadingGroups
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: <Widget>[
            const _OnboardingCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _requestBindCode,
                  icon: const Icon(Icons.pin_outlined),
                  label: const Text('获取绑定码'),
                ),
              ),
            ),
            _SectionTitle(
              title: '我关注的群',
              trailing: '${state.myGroups.length} 个',
            ),
            if (state.myGroups.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: EmptyState(
                  icon: Icons.group_off_outlined,
                  title: '还没有绑定任何群',
                  message: '先点上方「获取绑定码」，把机器人拉进群后\n发送绑定指令，刷新即可看到该群。',
                ),
              )
            else
              for (final group in state.myGroups)
                _GroupTile(
                  group: group,
                  subtitle: '已绑定',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.check_circle, size: 20, color: Color(0xFF2E7D32)),
                      IconButton(
                        tooltip: '解绑该群',
                        icon: const Icon(Icons.link_off_outlined, size: 18),
                        onPressed: () => _unbindGroup(group),
                      ),
                    ],
                  ),
                ),
            _SectionTitle(
              title: '机器人已加入的群',
              trailing: '${state.groups.length} 个',
            ),
            if (state.groups.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: EmptyState(
                  icon: Icons.hub_outlined,
                  title: '机器人还没有加入任何群',
                  message: '可先获取绑定码；绑定指令需要在机器人已加入的群里发送，\n群由管理员在 QQ 开放平台配置。',
                ),
              )
            else
              for (final group in state.groups)
                _GroupTile(
                  group: group,
                  subtitle: boundIds.contains(group.groupId) ? '已绑定，通知可见' : '未绑定，可在该群发送绑定指令',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Switch(
                        value: group.enabled,
                        onChanged: (value) => _toggleGroup(group, value),
                      ),
                      PopupMenuButton<String>(
                        tooltip: '更多操作',
                        onSelected: (value) {
                          if (value == 'rename') _renameGroup(group);
                          if (value == 'delete') _deleteGroup(group);
                        },
                        itemBuilder: (_) => const <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(value: 'rename', child: Text('备注群名')),
                          PopupMenuItem<String>(value: 'delete', child: Text('删除该群')),
                        ],
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
      child: Row(
        children: <Widget>[
          Text(title, style: titleStyleOf(context)),
          const Spacer(),
          if (trailing != null) Text(trailing!, style: captionStyleOf(context)),
        ],
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group, required this.subtitle, required this.trailing});

  final NoticeGroup group;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFEDEFF5)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: const CircleAvatar(child: Icon(Icons.forum_outlined, size: 20)),
        title: Text(group.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, style: captionStyleOf(context)),
        trailing: trailing,
      ),
    );
  }
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final steps = <String>[
      '点上方「获取绑定码」，得到 6 位数字码（10 分钟内有效）',
      '在手机 QQ 打开机器人已加入的目标群（见下方列表）',
      '在该群发送：@机器人 绑定 123456',
      '回到本页刷新，「我关注的群」出现该群即绑定成功',
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.assistant_outlined, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text('接入向导', style: titleStyleOf(context).copyWith(color: theme.colorScheme.primary)),
            ],
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < steps.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 18,
                    height: 18,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(fontSize: 11, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      steps[index],
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 绑定码弹窗：显示 6 位码与倒计时，可复制。
class _BindCodeDialog extends StatefulWidget {
  const _BindCodeDialog({required this.code});

  final BindCode code;

  @override
  State<_BindCodeDialog> createState() => _BindCodeDialogState();
}

class _BindCodeDialogState extends State<_BindCodeDialog> {
  Timer? _timer;
  late Duration _remaining = widget.code.remaining();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = widget.code.remaining();
      if (!mounted) return;
      setState(() => _remaining = remaining);
      if (remaining == Duration.zero) {
        _timer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expired = _remaining == Duration.zero;
    final minutes = _remaining.inMinutes.toString().padLeft(2, '0');
    final seconds = _remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return AlertDialog(
      title: const Text('群绑定码'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  widget.code.code,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 6,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  expired ? '已过期，请重新获取' : '有效期 $minutes:$seconds',
                  style: captionStyleOf(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '在机器人已加入的目标群发送：',
            style: captionStyleOf(context),
          ),
          const SizedBox(height: 4),
          SelectableText(
            '@机器人 绑定 ${widget.code.code}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Text(
            '发送成功后回到本页刷新，「我关注的群」中会出现该群。',
            textAlign: TextAlign.center,
            style: captionStyleOf(context),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: '@机器人 绑定 ${widget.code.code}'));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('绑定指令已复制')));
          },
          child: const Text('复制指令'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('完成'),
        ),
      ],
    );
  }
}
